# Copyright (C) 2026 David Neurieder
# SPDX-License-Identifier: AGPL-3.0-or-later

"""Keep the hand-written type stubs and runtime docstrings honest."""

from __future__ import annotations

import ast
from pathlib import Path

import pytest

import against_yesterday as ay
from against_yesterday import _native

STUB_PATH = Path(__file__).resolve().parents[1] / "against_yesterday" / "_native.pyi"


def _stub_declarations() -> tuple[dict[str, set[str]], dict[str, set[str]], set[str]]:
    tree = ast.parse(STUB_PATH.read_text(encoding="utf-8"))
    classes: dict[str, set[str]] = {}
    properties: dict[str, set[str]] = {}
    functions: set[str] = set()
    for node in tree.body:
        if isinstance(node, ast.ClassDef) and not node.name.startswith("_"):
            methods: set[str] = set()
            props: set[str] = set()
            for item in node.body:
                if not isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef)):
                    continue
                if item.name.startswith("_"):
                    continue
                is_property = any(
                    isinstance(dec, ast.Name) and dec.id == "property"
                    for dec in item.decorator_list
                )
                (props if is_property else methods).add(item.name)
            classes[node.name] = methods
            properties[node.name] = props
        elif (
            isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef))
            and not node.name.startswith("_")
        ):
            functions.add(node.name)
    return classes, properties, functions


def test_stub_matches_native_module_exports() -> None:
    classes, _, functions = _stub_declarations()
    runtime_public = {name for name in dir(_native) if not name.startswith("_")}
    assert runtime_public == set(classes) | functions


@pytest.mark.parametrize("class_name", sorted(_stub_declarations()[0]))
def test_stub_members_match_native_class(class_name: str) -> None:
    classes, properties, _ = _stub_declarations()
    cls = getattr(_native, class_name)
    runtime_methods = {name for name in dir(cls) if not name.startswith("_")}
    assert classes[class_name] | properties[class_name] == runtime_methods


def test_public_api_is_documented() -> None:
    classes, _, functions = _stub_declarations()
    for name in set(classes) | functions:
        obj = getattr(_native, name)
        assert obj.__doc__, f"{name} has no docstring"
    for class_name, methods in classes.items():
        cls = getattr(_native, class_name)
        for method in methods:
            assert getattr(cls, method).__doc__, f"{class_name}.{method} has no docstring"


def test_package_all_matches_stub_and_python_modules() -> None:
    classes, _, functions = _stub_declarations()
    # Iterator types are exposed by _native for typed iteration but are not
    # re-exported at the package root.
    public_stub = (set(classes) | functions) - {
        name for name in classes if name.endswith("Iterator")
    }
    expected = public_stub | set(ay.enums.__all__) | set(ay.errors.__all__) | {"__version__"}
    assert set(ay.__all__) == expected
