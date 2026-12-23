# *****************************************************************************************
# test_reset_dates.py
#
# Tests for reset-dates.py, run against scratch files
#
# Author   :  Gary Ash <gary.ash@icloud.com>
# Created  :  22-Dec-2026  9:27pm
# Modified :  22-Dec-2026  9:31pm
#
# Copyright © 2026 By Gary Ash All rights reserved.
# *****************************************************************************************
import importlib.util
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent.parent / "scripts" / "reset-dates.py"

_spec = importlib.util.spec_from_file_location("reset_dates", SCRIPT)
assert _spec is not None and _spec.loader is not None
reset_dates = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(reset_dates)


def set_reset_options(monkeypatch):
    monkeypatch.setattr(reset_dates, "timestamp", "22-Dec-2026  8:00pm")
    monkeypatch.setattr(reset_dates, "copyright_notice", "Copyright © 2026 By Gary Ash All rights reserved.")
    monkeypatch.setattr(reset_dates, "set_file_date_format", "12/22/26 08:00 PM")
    monkeypatch.setattr(reset_dates, "company_name", "Gary Ash")
    monkeypatch.setattr(reset_dates, "companies", ["Gary Ash", "CompanyName"])


def test_every_script_header_in_xcproj_gets_reset_dates_and_copyright(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        "{\n"
        '    "buildPhases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "# Created  :   1-Sep-2024  4:42pm",\n'
        '            "# Modified :   2-Sep-2024  4:42pm",\n'
        '            "# Copyright © 2024 By Gary Ash All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "# Created  :   1-Sep-2024  4:42pm",\n'
        '            "# Modified :",\n'
        '            "# Copyright © 2024 By CompanyName All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "    ],\n"
        "}\n",
        encoding="utf-8",
    )
    set_reset_options(monkeypatch)

    reset_dates.search_replace(project)

    assert project.read_text(encoding="utf-8") == (
        "{\n"
        '    "buildPhases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "# Created  :  22-Dec-2026  8:00pm",\n'
        '            "# Modified :",\n'
        '            "# Copyright © 2026 By Gary Ash All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "# Created  :  22-Dec-2026  8:00pm",\n'
        '            "# Modified :",\n'
        '            "# Copyright © 2026 By Gary Ash All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "    ],\n"
        "}\n"
    )


def test_xcproj_with_known_organization_gets_company_despite_foreign_copyright_first(monkeypatch, tmp_path):
    project = tmp_path / "project.xcproj"
    project.write_text(
        "{\n"
        '  "organization": "CompanyName",\n'
        '    "buildPhases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "# Copyright © 2024 By Somebody Else All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "# Created  :   1-Sep-2024  4:42pm",\n'
        '            "# Modified :   2-Sep-2024  4:42pm",\n'
        '            "# Copyright © 2024 By Gary Ash All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "    ],\n"
        "}\n",
        encoding="utf-8",
    )
    set_reset_options(monkeypatch)

    reset_dates.search_replace(project)

    assert project.read_text(encoding="utf-8") == (
        "{\n"
        '  "organization": "Gary Ash",\n'
        '    "buildPhases": [\n'
        "        {\n"
        '          "script": [\n'
        '            "# Copyright © 2024 By Somebody Else All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "        {\n"
        '          "script": [\n'
        '            "# Created  :  22-Dec-2026  8:00pm",\n'
        '            "# Modified :",\n'
        '            "# Copyright © 2026 By Gary Ash All rights reserved.",\n'
        '            "echo \\"hi\\"",\n'
        "          ],\n"
        "        },\n"
        "    ],\n"
        "}\n"
    )
