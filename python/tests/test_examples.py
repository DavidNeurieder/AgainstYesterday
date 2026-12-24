# Copyright (C) 2026 David Neurieder
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Execute the Python snippets in docs/examples/README.md as a single script."""

from __future__ import annotations

import re
from pathlib import Path

EXAMPLES = Path(__file__).resolve().parents[1] / "docs" / "examples" / "README.md"


def test_documented_examples_run() -> None:
    markdown = EXAMPLES.read_text(encoding="utf-8")
    blocks = re.findall(r"```python\n(.*?)```", markdown, flags=re.DOTALL)
    assert len(blocks) >= 5
    namespace: dict[str, object] = {"__name__": "__main__"}
    for index, block in enumerate(blocks):
        exec(compile(block, f"{EXAMPLES.name}#block{index + 1}", "exec"), namespace)
