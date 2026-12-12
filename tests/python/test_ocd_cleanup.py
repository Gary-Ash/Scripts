# *****************************************************************************************
# test_ocd_cleanup.py
#
# tests for the Python cleanup embedded in ocd.sh
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  25-Nov-2026  4:54pm
# Modified :  11-Dec-2026  9:29pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
# *****************************************************************************************
import plistlib
import types
from pathlib import Path

import pytest

SCRIPT = Path(__file__).resolve().parent.parent.parent / "scripts" / "ocd.sh"

# the cleanup is a quoted heredoc fed to python3 inside ocd.sh, so lift its body out and
# run it as a module; its main line is guarded by __name__ and does not run
_lines = SCRIPT.read_text().splitlines(keepends=True)
_start = next(i for i, line in enumerate(_lines) if "<<'PYTHON_CLEANUP'" in line) + 1
_end = _lines.index("PYTHON_CLEANUP\n", _start)
ocd_cleanup = types.ModuleType("ocd_cleanup")
exec(compile("".join(_lines[_start:_end]), str(SCRIPT), "exec"), ocd_cleanup.__dict__)  # noqa: S102


def write_plist_with_junk_key(tmp_path):
    plist_file = tmp_path / "com.example.ocdtest.plist"
    plist_file.write_bytes(plistlib.dumps({"RecentDocuments": ["/tmp/a.txt"], "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    return plist_file


@pytest.fixture
def run_calls(monkeypatch):
    """Records every subprocess.run argument list while still running the command."""
    calls = []
    real_run = ocd_cleanup.subprocess.run

    def spy_run(args, *rest, **kwargs):
        calls.append(list(args))
        return real_run(args, *rest, **kwargs)

    monkeypatch.setattr(ocd_cleanup.subprocess, "run", spy_run)
    return calls


def test_top_level_junk_key_is_removed_with_defaults_delete(run_calls, tmp_path):
    plist_file = write_plist_with_junk_key(tmp_path)

    ocd_cleanup.processFile(str(plist_file))

    assert ["defaults", "delete", str(tmp_path / "com.example.ocdtest"), "RecentDocuments"] in run_calls
    assert plistlib.loads(plist_file.read_bytes()) == {"KeepMe": "yes"}


def test_defaults_delete_runs_as_sudo_user_when_root(monkeypatch, tmp_path):
    plist_file = write_plist_with_junk_key(tmp_path)
    calls = []

    def fake_run(args, *rest, **kwargs):
        calls.append(list(args))
        return ocd_cleanup.subprocess.CompletedProcess(args, 0)

    monkeypatch.setattr(ocd_cleanup.subprocess, "run", fake_run)
    monkeypatch.setattr(ocd_cleanup.os, "geteuid", lambda: 0)
    monkeypatch.setenv("SUDO_USER", "someone")

    ocd_cleanup.processFile(str(plist_file))

    assert ["sudo", "-u", "someone", "defaults", "delete", str(tmp_path / "com.example.ocdtest"), "RecentDocuments"] in calls


def test_top_level_and_nested_values_junk_keys_are_both_removed(tmp_path):
    plist_file = tmp_path / "com.example.ocdnested.plist"
    plist_file.write_bytes(plistlib.dumps({"RecentDocuments": ["/tmp/a.txt"], "KeepMe": "yes", "values": {"RecentFindStrings": ["needle"], "KeepNested": 1}}, fmt=plistlib.FMT_BINARY))

    ocd_cleanup.processFile(str(plist_file))

    assert plistlib.loads(plist_file.read_bytes()) == {"KeepMe": "yes", "values": {"KeepNested": 1}}


def test_podcast_play_state_key_is_removed_with_defaults_delete(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Containers/com.apple.podcasts/Data/Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.apple.podcasts.plist"
    plist_file.write_bytes(plistlib.dumps({"playState:abc": 42, "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.podcastapp()

    assert ["defaults", "delete", str(prefs_dir / "com.apple.podcasts"), "playState:abc"] in run_calls
    assert plistlib.loads(plist_file.read_bytes()) == {"KeepMe": "yes"}


def test_pixelmator_pro_last_used_keys_are_removed_with_defaults_delete(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Containers/com.pixelmatorteam.pixelmator.x/Data/Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.pixelmatorteam.pixelmator.x.plist"
    plist_file.write_bytes(
        plistlib.dumps({"lastUsedColorDepthType": 8, "lastUsedImageDPI": 72, "lastUsedImageSize": "{1806.22, 1016}", "lastUsedUnitType": 1, "lastLaunchedAppVersion": "3.7"}, fmt=plistlib.FMT_BINARY)
    )
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.pixelmatorPro()

    domain = str(prefs_dir / "com.pixelmatorteam.pixelmator.x")
    assert sorted(call for call in run_calls if call[:2] == ["defaults", "delete"]) == [
        ["defaults", "delete", domain, "lastUsedColorDepthType"],
        ["defaults", "delete", domain, "lastUsedImageDPI"],
        ["defaults", "delete", domain, "lastUsedImageSize"],
        ["defaults", "delete", domain, "lastUsedUnitType"],
    ]
    assert plistlib.loads(plist_file.read_bytes()) == {"lastLaunchedAppVersion": "3.7"}


def test_pixelmator_pro_recents_collection_is_emptied_with_its_presets_deleted(monkeypatch, tmp_path):
    library = tmp_path / "Library/Group Containers/4R6749AYRE.com.pixelmator/Library/Application Support/com.pixelmatorteam.pixelmator.x/Presets/Documents.library"
    recents_id = "11111111-AAAA-4AAA-8AAA-111111111111"
    other_id = "22222222-BBBB-4BBB-8BBB-222222222222"
    recent_preset_ids = ["81E9A9BB-D3B6-4A9F-9AB6-E192618B3504", "B50D81AE-F328-4402-AE7B-B1EA8ADB4677"]
    other_preset_id = "33333333-CCCC-4CCC-8CCC-333333333333"
    files = {
        f"collections/{recents_id}.plist": {"created-at-base-version": 726, "id": recents_id, "name": "Recents", "options": 18, "presets-list": recent_preset_ids},
        f"collections/{other_id}.plist": {"created-at-base-version": 726, "id": other_id, "name": "Photo", "options": 18, "presets-list": [other_preset_id]},
        f"presets/{recent_preset_ids[0]}.plist": {"id": recent_preset_ids[0], "name": "Custom"},
        f"presets/{recent_preset_ids[1]}.plist": {"id": recent_preset_ids[1], "name": "Custom"},
        f"presets/{other_preset_id}.plist": {"id": other_preset_id, "name": "Postcard"},
    }
    (library / "collections").mkdir(parents=True)
    (library / "presets").mkdir()
    for name, contents in files.items():
        (library / name).write_bytes(plistlib.dumps(contents))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.pixelmatorPro()

    assert {str(path.relative_to(library)): plistlib.loads(path.read_bytes()) for path in library.rglob("*.plist")} == {
        f"collections/{recents_id}.plist": {"created-at-base-version": 726, "id": recents_id, "name": "Recents", "options": 18, "presets-list": []},
        f"collections/{other_id}.plist": {"created-at-base-version": 726, "id": other_id, "name": "Photo", "options": 18, "presets-list": [other_preset_id]},
        f"presets/{other_preset_id}.plist": {"id": other_preset_id, "name": "Postcard"},
    }


def test_texturepacker_users_key_is_removed_with_defaults_delete(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "de.code-and-web.TexturePacker.plist"
    plist_file.write_bytes(plistlib.dumps({"/Users/someone/project.tps": "recent", "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.texturePacker()

    assert ["defaults", "delete", str(prefs_dir / "de.code-and-web.TexturePacker"), "/Users/someone/project.tps"] in run_calls
    assert plistlib.loads(plist_file.read_bytes()) == {"KeepMe": "yes"}


def test_bbedit_saved_bounds_key_is_removed_with_defaults_delete(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Containers/com.barebones.bbedit/Data/Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.barebones.bbedit.plist"
    plist_file.write_bytes(plistlib.dumps({"InstaprojectWindowSavedBounds-1": "{0, 0, 100, 100}", "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.BBEdit()

    assert ["defaults", "delete", str(prefs_dir / "com.barebones.bbedit"), "InstaprojectWindowSavedBounds-1"] in run_calls
    assert plistlib.loads(plist_file.read_bytes()) == {"KeepMe": "yes"}


def test_books_recents_last_cleared_is_set_with_defaults_write_string(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Containers/com.apple.iBooksX/Data/Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.apple.iBooksX.plist"
    plist_file.write_bytes(plistlib.dumps({"KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.books()

    write_prefix = ["defaults", "write", str(prefs_dir / "com.apple.iBooksX"), "BKRecentsLastCleared", "-string"]
    write_calls = [call for call in run_calls if call[:5] == write_prefix]
    assert len(write_calls) == 1, run_calls
    date_string = write_calls[0][-1]
    plist = plistlib.loads(plist_file.read_bytes())
    assert isinstance(date_string, str)
    assert plist["BKRecentsLastCleared"] == date_string
    assert plist["KeepMe"] == "yes"


def test_xcode_template_options_and_nav_root_are_set_with_defaults_write(monkeypatch, run_calls, tmp_path):
    prefs_dir = tmp_path / "Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.apple.dt.Xcode.plist"
    plist_file.write_bytes(plistlib.dumps({"IDETemplateOptions": {"languageChoice": "Objective-C", "old": "x"}, "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.xcode()

    domain = str(prefs_dir / "com.apple.dt.Xcode")
    assert ["defaults", "write", domain, "IDETemplateOptions", "-dict", "languageChoice", "Swift", "bundleIdentifierPrefix", "com.geedbla", "ORGANIZATIONNAME", "Gee Dbl A"] in run_calls
    assert ["defaults", "write", domain, "NSNavLastRootDirectory", "-string", f"{tmp_path}/Developer/"] in run_calls
    plist = plistlib.loads(plist_file.read_bytes())
    assert plist["IDETemplateOptions"] == {"languageChoice": "Swift", "bundleIdentifierPrefix": "com.geedbla", "ORGANIZATIONNAME": "Gee Dbl A"}
    assert plist["NSNavLastRootDirectory"] == f"{tmp_path}/Developer/"
    assert plist["KeepMe"] == "yes"


def test_sublime_text_nav_root_is_set_with_defaults_write_string(monkeypatch, run_calls, tmp_path):
    session_dir = tmp_path / "Library/Application Support/Sublime Text/Local"
    session_dir.mkdir(parents=True)
    (session_dir / "Session.sublime_session").write_text("{}")
    prefs_dir = tmp_path / "Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.sublimetext.4.plist"
    plist_file.write_bytes(plistlib.dumps({"NSNavLastRootDirectory": "/old/place/", "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.sublimeText()

    assert ["defaults", "write", str(prefs_dir / "com.sublimetext.4"), "NSNavLastRootDirectory", "-string", f"{tmp_path}/Developer/"] in run_calls
    plist = plistlib.loads(plist_file.read_bytes())
    assert plist["NSNavLastRootDirectory"] == f"{tmp_path}/Developer/"
    assert plist["KeepMe"] == "yes"


def test_sublime_merge_nav_root_is_set_with_defaults_write_string(monkeypatch, run_calls, tmp_path):
    session_dir = tmp_path / "Library/Application Support/Sublime Merge/Local"
    session_dir.mkdir(parents=True)
    (session_dir / "Session.sublime_session").write_text("{}")
    prefs_dir = tmp_path / "Library/Preferences"
    prefs_dir.mkdir(parents=True)
    plist_file = prefs_dir / "com.sublimemerge.plist"
    plist_file.write_bytes(plistlib.dumps({"NSNavLastRootDirectory": "/old/place/", "KeepMe": "yes"}, fmt=plistlib.FMT_BINARY))
    monkeypatch.setattr(ocd_cleanup, "HOME", str(tmp_path))

    ocd_cleanup.sublimeMerge()

    assert ["defaults", "write", str(prefs_dir / "com.sublimemerge"), "NSNavLastRootDirectory", "-string", f"{tmp_path}/Developer/"] in run_calls
    plist = plistlib.loads(plist_file.read_bytes())
    assert plist["NSNavLastRootDirectory"] == f"{tmp_path}/Developer/"
    assert plist["KeepMe"] == "yes"


def test_ruff_cache_in_home_is_deleted_with_its_folder():
    assert (f"{ocd_cleanup.HOME}/.ruff_cache", 0) in ocd_cleanup.ITEMS_TO_DELETE
