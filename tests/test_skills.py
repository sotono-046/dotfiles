"""Keep agent/skills loadable by every runtime and its inventory in step with the directories."""

from pathlib import Path
import re
import unittest


REPO = Path(__file__).resolve().parents[1]
SKILLS = REPO / 'agent' / 'skills'
INVENTORY = SKILLS / 'README.md'
BUNDLED_DIRECTORIES = ('scripts', 'references', 'assets', 'templates', 'examples')

# Claude Code names a skill after its directory and Codex after `name`, so a mismatch
# gives one skill two names. Listed here until the owner picks one.
NAME_EXCEPTIONS = {'eagle-skill': 'eagle'}


def skill_directories():
    return sorted(
        path for path in SKILLS.iterdir()
        if path.is_dir() and not path.name.startswith('.') and '.dotbackup.' not in path.name
    )


def frontmatter(skill):
    text = (skill / 'SKILL.md').read_text(encoding='utf-8')
    match = re.match(r'---\n(.*?)\n---\n', text, re.S)
    if not match:
        return {}
    fields = {}
    key = None
    for line in match.group(1).splitlines():
        top_level = re.match(r'^([A-Za-z][\w-]*):\s*(.*)$', line)
        if top_level:
            key = top_level.group(1)
            fields[key] = top_level.group(2).strip()
        elif key:
            fields[key] = f'{fields[key]} {line.strip()}'.strip()
    return fields


class SkillTests(unittest.TestCase):
    def test_every_skill_has_a_name_matching_its_directory_and_a_description(self):
        for skill in skill_directories():
            with self.subTest(skill=skill.name):
                self.assertTrue((skill / 'SKILL.md').is_file(), 'SKILL.md is missing')
                fields = frontmatter(skill)
                self.assertEqual(fields.get('name'), NAME_EXCEPTIONS.get(skill.name, skill.name))
                self.assertGreater(len(fields.get('description', '').strip('"\' >|')), 20)

    def test_bundled_files_named_in_skill_md_exist(self):
        for skill in skill_directories():
            text = (skill / 'SKILL.md').read_text(encoding='utf-8')
            linked = re.findall(r'\]\(((?!/)[\w./-]+\.\w+)(?:#[^)]*)?\)', text)
            quoted = re.findall(r'`((?:%s)/[\w./-]+)`' % '|'.join(BUNDLED_DIRECTORIES), text)
            # A backticked scripts/... can also name a file in the project the skill works on,
            # so it is only checked when the skill ships a directory of that name.
            quoted = [path for path in quoted if (skill / path.split('/')[0]).is_dir()]
            for reference in sorted(set(linked + quoted)):
                with self.subTest(skill=skill.name, reference=reference):
                    self.assertTrue((skill / reference.split('#')[0]).exists(), 'referenced file is missing')

    def test_inventory_lists_exactly_the_skill_directories(self):
        listed = re.findall(r'^\| `([\w-]+)` \|', INVENTORY.read_text(encoding='utf-8'), re.M)
        self.assertEqual(sorted(listed), [skill.name for skill in skill_directories()])


if __name__ == '__main__':
    unittest.main()
