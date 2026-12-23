# *****************************************************************************************
# test_new_xcode_project.py
#
# tests for new-xcode-project.py
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026  8:02pm
# Modified :  23-Dec-2026  2:38pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
# *****************************************************************************************
import importlib.util
import zipfile
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent.parent / "scripts" / "new-xcode-project.py"

_spec = importlib.util.spec_from_file_location("new_xcode_project", SCRIPT)
assert _spec is not None and _spec.loader is not None
new_xcode_project = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(new_xcode_project)


def make_shared_files(templates):
    files = templates / "_Files"
    (files / "BuildEnv").mkdir(parents=True)
    (files / "BuildEnv" / "ci.sh").write_text("#!/usr/bin/env bash\n")
    for name in (".swiftlint.yml", ".gitignore", "LICENSE-Open.md", "IDETemplateMacros.plist", ".xcodesamplecode.plist"):
        (files / name).write_text(f"{name}\n")
    with zipfile.ZipFile(files / "Assets.xcassets.zip", "w") as archive:
        archive.writestr("Assets.xcassets/Contents.json", "{}\n")


def exit_code_of(function):
    try:
        function()
    except SystemExit as error:
        return error.code
    return None


def test_template_without_resources_folder_generates_project_without_asset_catalog(monkeypatch, tmp_path):
    templates = tmp_path / "templates"
    make_shared_files(templates)
    (templates / "CLITool" / "CLITool.xcodeproj").mkdir(parents=True)
    (templates / "CLITool" / "CLITool.xcodeproj" / "project.pbxproj").write_text("// !$*UTF8*$!\n")
    (templates / "CLITool" / "CLITool").mkdir()
    (templates / "CLITool" / "CLITool" / "main.swift").write_text('print("hello")\n')
    location = tmp_path / "projects"
    location.mkdir()
    monkeypatch.chdir(tmp_path)
    monkeypatch.setattr(new_xcode_project, "TEMPLATE_LOCATION", f"{templates}/")
    monkeypatch.setitem(new_xcode_project.options, "projectTemplate", "CLITool")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setitem(new_xcode_project.options, "projectLocation", str(location))
    monkeypatch.setitem(new_xcode_project.options, "setupGithub", False)
    monkeypatch.setitem(new_xcode_project.options, "openXcode", False)

    exit_code = exit_code_of(new_xcode_project.create_project_file_structure)

    assert exit_code is None
    macros = location / "Demo" / "Demo.xcodeproj" / "xcuserdata" / "IDETemplateMacros.plist"
    assert macros.read_text() == "IDETemplateMacros.plist\n"
    assert list((location / "Demo").rglob("Assets.xcassets*")) == []


def test_project_name_replaces_template_name_in_scheme_without_copyright_line(monkeypatch, tmp_path):
    scheme = tmp_path / "Demo.xcscheme"
    scheme.write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        "<Scheme>\n"
        "   <BuildableReference\n"
        '      BuildableName = "CLIToolTests.xctest"\n'
        '      BlueprintName = "CLITool"\n'
        '      ReferencedContainer = "container:CLITool.xcodeproj">\n'
        "   </BuildableReference>\n"
        "</Scheme>\n"
    )
    monkeypatch.setitem(new_xcode_project.options, "projectTemplate", "CLITool")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setattr(new_xcode_project, "set_file_date_format", "12/22/26 08:00 PM")

    new_xcode_project.search_replace(str(scheme))

    assert scheme.read_text() == (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        "<Scheme>\n"
        "   <BuildableReference\n"
        '      BuildableName = "DemoTests.xctest"\n'
        '      BlueprintName = "Demo"\n'
        '      ReferencedContainer = "container:Demo.xcodeproj">\n'
        "   </BuildableReference>\n"
        "</Scheme>\n"
    )


def test_project_name_replaces_template_name_in_storyboard_without_copyright_line(monkeypatch, tmp_path):
    storyboard = tmp_path / "Main.storyboard"
    storyboard.write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        "<items>\n"
        '    <menuItem title="AppKitProject" id="1Xt-HY-uBw"/>\n'
        '    <menuItem title="About AppKitProject" id="5kV-Vb-QxS">\n'
        '        <modifierMask key="keyEquivalentModifierMask"/>\n'
        "    </menuItem>\n"
        "</items>\n"
    )
    monkeypatch.setitem(new_xcode_project.options, "projectTemplate", "AppKitProject")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setattr(new_xcode_project, "set_file_date_format", "12/22/26 08:00 PM")

    new_xcode_project.search_replace(str(storyboard))

    assert storyboard.read_text() == (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        "<items>\n"
        '    <menuItem title="Demo" id="1Xt-HY-uBw"/>\n'
        '    <menuItem title="About Demo" id="5kV-Vb-QxS">\n'
        '        <modifierMask key="keyEquivalentModifierMask"/>\n'
        "    </menuItem>\n"
        "</items>\n"
    )


def set_xcproj_options(monkeypatch):
    monkeypatch.setitem(new_xcode_project.options, "projectTemplate", "CLITool")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setitem(new_xcode_project.options, "companyName", "Acme Tools")
    monkeypatch.setattr(new_xcode_project, "set_file_date_format", "12/22/26 08:00 PM")


def test_xcproj_without_copyright_line_gets_company_name_and_bundle_identifier(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        "{\n"
        '  "organization": "Gary Ash",\n'
        '  "targets": [\n'
        "    {\n"
        '      "name": "CLITool",\n'
        '      "product": "Products/CLITool",\n'
        '      "build-settings": {\n'
        '        "GENERATE_INFOPLIST_FILE": "YES",\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.geedbla.CLITool",\n'
        '        "PRODUCT_NAME": "$(TARGET_NAME)",\n'
        "      },\n"
        "    },\n"
        "  ],\n"
        "}\n"
    )
    set_xcproj_options(monkeypatch)
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "com.acmetools.Demo")

    new_xcode_project.search_replace(str(project))

    assert project.read_text() == (
        "{\n"
        '  "organization": "Acme Tools",\n'
        '  "targets": [\n'
        "    {\n"
        '      "name": "Demo",\n'
        '      "product": "Products/Demo",\n'
        '      "build-settings": {\n'
        '        "GENERATE_INFOPLIST_FILE": "YES",\n'
        '        "INFOPLIST_KEY_CFBundleDisplayName": "Demo",\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.acmetools.Demo",\n'
        '        "PRODUCT_NAME": "$(TARGET_NAME)",\n'
        "      },\n"
        "    },\n"
        "  ],\n"
        "}\n"
    )


def test_xcproj_test_targets_get_bundle_identifier_with_their_own_suffix(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        "{\n"
        '  "targets": [\n'
        "    {\n"
        '      "name": "CLITool",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.geedbla.CLITool",\n'
        "      },\n"
        "    },\n"
        "    {\n"
        '      "name": "CLIToolTests",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.geedbla.CLIToolTests",\n'
        "      },\n"
        "    },\n"
        "    {\n"
        '      "name": "CLIToolUITests",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.CompanyName.CLIToolUITests",\n'
        "      },\n"
        "    },\n"
        "  ],\n"
        "}\n"
    )
    set_xcproj_options(monkeypatch)
    monkeypatch.setitem(new_xcode_project.options, "projectName", "LoadTests")
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "com.acmetools.LoadTests")

    new_xcode_project.search_replace(str(project))

    assert project.read_text() == (
        "{\n"
        '  "targets": [\n'
        "    {\n"
        '      "name": "LoadTests",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.acmetools.LoadTests",\n'
        "      },\n"
        "    },\n"
        "    {\n"
        '      "name": "LoadTestsTests",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.acmetools.LoadTestsTests",\n'
        "      },\n"
        "    },\n"
        "    {\n"
        '      "name": "LoadTestsUITests",\n'
        '      "build-settings": {\n'
        '        "PRODUCT_BUNDLE_IDENTIFIER": "com.acmetools.LoadTestsUITests",\n'
        "      },\n"
        "    },\n"
        "  ],\n"
        "}\n"
    )


def test_every_script_header_in_xcproj_gets_new_dates_and_copyright(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        "{\n"
        '  "build-phases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "#!/usr/bin/env zsh",\n'
        '            "# Author   :  Gary Ash <gary.ash@icloud.com>",\n'
        '            "# Created  :   1-Sep-2024  4:42pm",\n'
        '            "# Modified :   2-Sep-2024  4:42pm",\n'
        '            "#",\n'
        '            "# Copyright © 2024 By CompanyName All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        '            "",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "#!/usr/bin/env bash",\n'
        '            "# Author   :  Gary Ash <gary.ash@icloud.com>",\n'
        '            "# Created  :  14-Mar-2025  9:05am",\n'
        '            "# Modified :  15-Mar-2025 10:30am",\n'
        '            "#",\n'
        '            "# Copyright © 2025 By Gary Ash All rights reserved.",\n'
        '            "echo \\"bye\\"",\n'
        '            "",\n'
        "          ],\n"
        "        },\n"
        "  ],\n"
        "}\n",
        encoding="utf-8",
    )
    set_xcproj_options(monkeypatch)
    monkeypatch.setitem(new_xcode_project.options, "inFileLicense", False)
    monkeypatch.setattr(new_xcode_project, "timestamp", "22-Dec-2026  8:00pm")
    monkeypatch.setattr(new_xcode_project, "copyright_notice", "Copyright © 2026 By Acme Tools All rights reserved.")

    new_xcode_project.search_replace(str(project))

    assert project.read_text(encoding="utf-8") == (
        "{\n"
        '  "build-phases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "#!/usr/bin/env zsh",\n'
        '            "# Author   :  Gary Ash <gary.ash@icloud.com>",\n'
        '            "# Created  :  22-Dec-2026  8:00pm",\n'
        '            "# Modified :",\n'
        '            "#",\n'
        '            "# Copyright © 2026 By Acme Tools All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        '            "",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "#!/usr/bin/env bash",\n'
        '            "# Author   :  Gary Ash <gary.ash@icloud.com>",\n'
        '            "# Created  :  22-Dec-2026  8:00pm",\n'
        '            "# Modified :",\n'
        '            "#",\n'
        '            "# Copyright © 2026 By Acme Tools All rights reserved.",\n'
        '            "echo \\"bye\\"",\n'
        '            "",\n'
        "          ],\n"
        "        },\n"
        "  ],\n"
        "}\n"
    )


def test_in_file_license_in_xcproj_script_is_one_json_string_per_line(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        '{\n          "script": [\n            "# Modified :",\n            "# Copyright © 2024 By CompanyName All rights reserved.",\n            "echo \\"hi\\"",\n          ],\n}\n',
        encoding="utf-8",
    )
    set_xcproj_options(monkeypatch)
    monkeypatch.setitem(new_xcode_project.options, "inFileLicense", True)
    monkeypatch.setattr(new_xcode_project, "timestamp", "22-Dec-2026  8:00pm")
    monkeypatch.setattr(new_xcode_project, "copyright_notice", "Copyright © 2026 By Acme Tools All rights reserved.")
    monkeypatch.setattr(new_xcode_project, "license_text", 'Copyright © 2026 By Acme Tools All rights reserved.\n\nProvided "AS IS".')

    new_xcode_project.search_replace(str(project))

    assert project.read_text(encoding="utf-8") == (
        "{\n"
        '          "script": [\n'
        '            "# Modified :",\n'
        '            "# Copyright © 2026 By Acme Tools All rights reserved.",\n'
        '            "# ",\n'
        '            "# Provided \\"AS IS\\".",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "}\n"
    )


def test_bundle_identifier_with_uppercase_letters_digits_and_hyphens_is_accepted(monkeypatch):
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "com.acme-tools.MyApp2")

    exit_code = exit_code_of(new_xcode_project.validate_bundle_identifier)

    assert exit_code is None
    assert new_xcode_project.options["bundleIdentifier"] == "com.acme-tools.MyApp2"


def test_bundle_identifier_of_two_parts_is_reported_as_invalid(monkeypatch, capsys):
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "com.acme")

    exit_code = exit_code_of(new_xcode_project.validate_bundle_identifier)

    assert "*** Error: Invalid bundle identifier - com.acme" in capsys.readouterr().err
    assert exit_code == 1


def test_company_name_in_non_english_letters_is_written_in_latin_letters_in_bundle_identifier(monkeypatch):
    monkeypatch.setitem(new_xcode_project.options, "companyName", "株式会社 Müller")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "")

    new_xcode_project.validate_bundle_identifier()

    assert new_xcode_project.options["bundleIdentifier"] == "com.zhushihuishemuller.Demo"


def test_bundle_identifier_in_non_english_letters_is_converted_to_latin_letters(monkeypatch):
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "com.株式会社-müller.МоёApp")

    exit_code = exit_code_of(new_xcode_project.validate_bundle_identifier)

    assert new_xcode_project.options["bundleIdentifier"] == "com.zhushihuishe-muller.MoeApp"
    assert exit_code is None


def test_company_name_with_nothing_to_make_an_identifier_from_is_reported_with_request_for_bundle_identifier(monkeypatch, capsys):
    monkeypatch.setitem(new_xcode_project.options, "companyName", "★★")
    monkeypatch.setitem(new_xcode_project.options, "projectName", "Demo")
    monkeypatch.setitem(new_xcode_project.options, "bundleIdentifier", "")

    exit_code = exit_code_of(new_xcode_project.validate_bundle_identifier)

    assert "*** Error: Unable to make a bundle identifier from '★★', give one on the command line" in capsys.readouterr().err
    assert exit_code == 1
