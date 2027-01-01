"""Exercise install.ps1 against disposable homes with PowerShell 7; skipped where pwsh is absent."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from test_install import REPO, SKILLS, snapshot


SKILL_HOMES = ('.claude/skills', '.codex/skills', '.cursor/skills', '.gemini/skills', '.pi/agent/skills')


@unittest.skipUnless(shutil.which('pwsh'), 'pwsh (PowerShell 7) is not installed')
class InstallPs1Tests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='dotfiles-install-ps1-test-')
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name).resolve() / 'home with spaces'
        self.home.mkdir()
        self.backups = self.home / '.local/state/dotfiles/backups'

    def run_ps1(self, *args, target=None, success=True):
        env = os.environ.copy()
        env['DOTFILES_TARGET_HOME'] = str(self.home if target is None else target)
        result = subprocess.run(
            ['pwsh', '-NoProfile', '-File', str(REPO / 'install.ps1'), *args],
            cwd=REPO, env=env, text=True, capture_output=True, timeout=120,
        )
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def write_skill(self, relative, content):
        path = self.home / relative / 'SKILL.md'
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content)
        return path

    def test_default_run_links_prompt_and_agent_config_and_repeats_cleanly(self):
        fresh = Path(self.temp.name).resolve() / 'not-created'
        self.run_ps1('-DryRun', target=fresh)
        self.assertFalse(fresh.exists())
        self.run_ps1()
        expected = {
            '.config/starship.toml': 'starship.toml',
            '.config/ccstatusline/settings.json': 'ccstatusline.json',
            '.claude/CLAUDE.md': 'agent/CLAUDE.md',
            '.codex/AGENTS.md': 'agent/AGENTS.md',
            '.claude/settings.json': 'agent/settings.json',
            '.claude/agents': 'agent/agents',
            '.pi/agent/prompts/herdr.md': 'agent/prompts/herdr.md',
        }
        for destination, source in expected.items():
            installed = self.home / destination
            self.assertTrue(installed.is_symlink(), installed)
            self.assertEqual(installed.resolve(), (REPO / source).resolve())
        for skills_home in SKILL_HOMES:
            installed = self.home / skills_home / 'git-ops'
            self.assertTrue(installed.is_symlink(), installed)
            self.assertEqual(installed.resolve(), (SKILLS / 'git-ops').resolve())
        self.assertFalse((self.home / '.zshrc').exists())
        before = snapshot(self.home)
        self.run_ps1()
        self.assertEqual(before, snapshot(self.home))

    def test_existing_user_files_are_backed_up_and_user_skills_survive(self):
        settings = self.home / '.claude/settings.json'
        settings.parent.mkdir()
        settings.write_text('{"model":"user-model"}')
        dangling = self.home / '.codex/AGENTS.md'
        dangling.parent.mkdir()
        dangling.symlink_to(self.home / 'gone.md')
        user = self.write_skill('.claude/skills/personal-only', 'user skill')
        replaced = self.write_skill('.claude/skills/git-ops', 'replaced skill')
        before = snapshot(self.home)
        result = self.run_ps1('-AgentOnly', '-DryRun')
        self.assertIn('.local/state/dotfiles/backups', result.stdout)
        self.assertEqual(before, snapshot(self.home))
        self.run_ps1('-AgentOnly')
        self.assertEqual(settings.resolve(), (REPO / 'agent/settings.json').resolve())
        self.assertEqual(dangling.resolve(), (REPO / 'agent/AGENTS.md').resolve())
        self.assertEqual(user.read_text(), 'user skill')
        self.assertTrue(replaced.parent.is_symlink())
        kept = [p.read_text() for p in self.backups.rglob('settings.json.dotbackup.*')]
        self.assertEqual(kept, ['{"model":"user-model"}'])
        self.assertEqual({p.read_text() for p in self.backups.rglob('SKILL.md')}, {'replaced skill'})
        moved_links = [p for p in self.backups.rglob('AGENTS.md.dotbackup.*') if p.is_symlink()]
        self.assertEqual([os.readlink(p) for p in moved_links], [str(self.home / 'gone.md')])

    def test_stale_managed_skill_links_go_and_foreign_links_stay(self):
        skills_home = self.home / '.claude/skills'
        skills_home.mkdir(parents=True)
        stale = skills_home / 'retired-skill'
        stale.symlink_to(SKILLS / 'retired-skill')
        elsewhere = self.home / 'elsewhere'
        elsewhere.mkdir()
        foreign = skills_home / 'from-another-tool'
        foreign.symlink_to(elsewhere, target_is_directory=True)
        self.run_ps1('-SkillsOnly')
        self.assertFalse(stale.is_symlink())
        self.assertEqual(os.readlink(foreign), str(elsewhere))
        self.assertFalse((self.home / '.claude/CLAUDE.md').exists())
        self.assertFalse(self.backups.exists())

    def test_whole_directory_link_becomes_a_real_directory_without_touching_the_repo(self):
        target = self.home / '.codex/skills'
        target.parent.mkdir()
        target.symlink_to(SKILLS, target_is_directory=True)
        before = snapshot(SKILLS)
        self.run_ps1('-SkillsOnly', '-DryRun')
        self.assertTrue(target.is_symlink())
        self.run_ps1('-SkillsOnly')
        self.assertFalse(target.is_symlink())
        self.assertEqual(before, snapshot(SKILLS))
        self.assertEqual(snapshot(target / '.system'), snapshot(SKILLS / '.system'))

    @unittest.skipIf(os.name == 'nt', 'install.sh refuses to run on native Windows')
    def test_agent_links_match_install_sh(self):
        bash_home = Path(self.temp.name).resolve() / 'bash home'
        bash_home.mkdir()
        env = os.environ.copy()
        env['DOTFILES_TARGET_HOME'] = str(bash_home)
        subprocess.run(
            ['bash', str(REPO / 'install.sh'), '--agent-only'],
            cwd=REPO, env=env, check=True, capture_output=True, timeout=60,
        )
        self.run_ps1('-AgentOnly')
        from_bash, from_ps1 = snapshot(bash_home), snapshot(self.home)
        differing = sorted(
            path for path in from_bash.keys() | from_ps1.keys() if from_bash.get(path) != from_ps1.get(path)
        )
        self.assertEqual(differing, [], 'install.sh and install.ps1 disagree on these paths')

    def test_conflicting_modes_and_unsafe_homes_are_rejected(self):
        self.assertEqual(self.run_ps1('-AgentOnly', '-SkillsOnly', success=False).returncode, 2)
        for target in (os.path.abspath(os.sep), 'relative-home', str(self.home / '..' / 'sibling')):
            self.assertEqual(self.run_ps1('-AgentOnly', '-DryRun', target=target, success=False).returncode, 2)
        self.assertEqual(snapshot(self.home), {})


if __name__ == '__main__':
    unittest.main()
