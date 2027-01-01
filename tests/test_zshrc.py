"""Start an interactive zsh from the tracked .zshrc in a disposable home on whatever OS runs the test."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


REPO = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which('zsh'), 'zsh is not installed')
class ZshrcTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='dotfiles-zshrc-test-')
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name).resolve() / 'home with spaces'
        self.home.mkdir()
        (self.home / '.zshrc').symlink_to(REPO / '.zshrc')

    def run_zsh(self, script, **extra_env):
        # A bare PATH stands in for a machine where starship, brew, and the agent CLIs are not installed yet.
        env = {
            'HOME': str(self.home), 'ZDOTDIR': str(self.home),
            'PATH': '/usr/bin:/bin', 'TERM': 'xterm-256color', **extra_env,
        }
        return subprocess.run(
            ['zsh', '-ic', script], env=env, text=True, capture_output=True, timeout=60,
        )

    def test_startup_is_clean_and_finds_the_checkout_through_the_symlink(self):
        result = self.run_zsh('print -r -- "root=$DOTFILES_ROOT"; whence -w repo wt new claude-ro')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stderr, '')
        self.assertIn(f'root={REPO}', result.stdout)
        for name in ('repo', 'wt', 'new', 'claude-ro'):
            self.assertIn(f'{name}: function', result.stdout)

    def test_repo_cache_freshness_follows_the_ttl(self):
        cache = self.home / 'repos.tsv'
        cache.write_text('label\t/path\n')
        fresh = self.run_zsh(f'_repo_cache_is_fresh {str(cache)!r}')
        self.assertEqual(fresh.returncode, 0, fresh.stderr)
        expired = self.run_zsh(f'_repo_cache_is_fresh {str(cache)!r}', REPO_CACHE_TTL='0')
        self.assertEqual(expired.returncode, 1, expired.stderr)
        missing = self.run_zsh(f'_repo_cache_is_fresh {str(self.home / "absent.tsv")!r}')
        self.assertEqual(missing.returncode, 1, missing.stderr)

    def test_work_dir_can_be_set_per_machine(self):
        default = self.run_zsh('print -r -- "$WORK_DIR"')
        self.assertEqual(default.stdout.strip().splitlines()[-1], str(self.home / 'Documents'))
        custom = self.run_zsh('print -r -- "$WORK_DIR"', WORK_DIR='/srv/src')
        self.assertEqual(custom.stdout.strip().splitlines()[-1], '/srv/src')

    def test_tailscale_alias_exists_only_where_the_mac_app_does(self):
        result = self.run_zsh('alias tailscale; true')
        app_cli = Path('/Applications/Tailscale.app/Contents/MacOS/Tailscale')
        self.assertEqual('tailscale=' in result.stdout, app_cli.exists(), result.stdout)


if __name__ == '__main__':
    unittest.main()
