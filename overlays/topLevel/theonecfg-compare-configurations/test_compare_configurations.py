"""Checks for the parts of compare_configurations that need no store and no git. Run at build time."""

import unittest

from compare_configurations import lock_pins, parse_graph, root_causes, store_name

A = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
B = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
C = "cccccccccccccccccccccccccccccccc"
D = "dddddddddddddddddddddddddddddddd"
E = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"


class StoreName(unittest.TestCase):
    def test_derivation(self):
        self.assertEqual(store_name(f"/nix/store/{A}-users-groups.json.drv"), "users-groups.json")

    def test_source(self):
        self.assertEqual(store_name(f"/nix/store/{A}-default-builder.sh"), "default-builder.sh")

    def test_base_name_only(self):
        self.assertEqual(store_name(f"{A}-hello-2.12.drv"), "hello-2.12")


class ParseGraph(unittest.TestCase):
    # The format `nix-store --query --graph` prints: an edge points from a reference to its referrer.
    DOT = f"""digraph G {{
"{A}-top.drv" [label = "top.drv", shape = box, style = filled, fillcolor = "#ff0000"];
"{B}-dep.drv" -> "{A}-top.drv" [color = "black"];
"{C}-builder.sh" -> "{A}-top.drv" [color = "red"];
"{B}-dep.drv" [label = "dep.drv", shape = box, style = filled, fillcolor = "#ff0000"];
"{C}-builder.sh" -> "{B}-dep.drv" [color = "green"];
"{C}-builder.sh" [label = "builder.sh", shape = box, style = filled, fillcolor = "#ff0000"];
}}
"""

    def test_references_point_from_referrer_to_reference(self):
        self.assertEqual(
            parse_graph(self.DOT),
            {
                f"{A}-top.drv": {f"{B}-dep.drv", f"{C}-builder.sh"},
                f"{B}-dep.drv": {f"{C}-builder.sh"},
                f"{C}-builder.sh": set(),
            },
        )

    def test_single_node_without_edges(self):
        dot = f'digraph G {{\n"{A}-lone.drv" [label = "lone.drv", shape = box];\n}}\n'
        self.assertEqual(parse_graph(dot), {f"{A}-lone.drv": set()})


class RootCauses(unittest.TestCase):
    def test_new_path_with_only_old_references_is_a_root_cause(self):
        # top -> mid -> leaf, where leaf changed and stdenv did not.
        references = {"top": {"mid", "stdenv"}, "mid": {"leaf", "stdenv"}, "leaf": {"stdenv"}, "stdenv": set()}
        self.assertEqual(root_causes({"stdenv"}, references), {"leaf"})

    def test_two_independent_root_causes(self):
        references = {"top": {"x", "y"}, "x": {"shared"}, "y": set(), "shared": set()}
        self.assertEqual(root_causes({"shared"}, references), {"x", "y"})

    def test_changed_source_is_the_root_cause_not_its_user(self):
        references = {"top": {"script.sh"}, "script.sh": set()}
        self.assertEqual(root_causes(set(), references), {"script.sh"})

    def test_same_closure_has_no_root_cause(self):
        references = {"top": {"dep"}, "dep": set()}
        self.assertEqual(root_causes({"top", "dep"}, references), set())


class LockPins(unittest.TestCase):
    @staticmethod
    def lock(nixpkgs_label):
        # home-manager follows the root's nixpkgs; flake-utils is an input of home-manager only.
        return {
            "nodes": {
                "root": {"inputs": {"nixpkgs": nixpkgs_label, "home-manager": "home-manager"}},
                nixpkgs_label: {"locked": {"rev": "1111111aaaa", "narHash": "sha256-N"}},
                "home-manager": {
                    "inputs": {"nixpkgs": ["nixpkgs"], "flake-utils": "flake-utils"},
                    "locked": {"rev": "2222222bbbb", "narHash": "sha256-H"},
                },
                "flake-utils": {"locked": {"narHash": "sha256-F"}},
            }
        }

    def test_pins_are_keyed_by_input_path(self):
        self.assertEqual(
            lock_pins(self.lock("nixpkgs")),
            {
                "nixpkgs": "1111111",
                "home-manager": "2222222",
                "home-manager/nixpkgs": "1111111 (follows nixpkgs)",
                "home-manager/flake-utils": "sha256-F",
            },
        )

    def test_node_label_does_not_matter(self):
        self.assertEqual(lock_pins(self.lock("nixpkgs")), lock_pins(self.lock("nixpkgs_2")))


if __name__ == "__main__":
    unittest.main()
