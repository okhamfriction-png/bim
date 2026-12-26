"""La boîte de dépôt des Notes : python3 -B mcp/essais/note_test.py (faux dépôt en mémoire)."""
import base64
import contextlib
import importlib.machinery
import importlib.util
import io
import json
import pathlib
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
ICI = pathlib.Path(__file__).resolve().parent
_l = importlib.machinery.SourceFileLoader("bimcli", str(ICI.parent.parent / "bin" / "bim"))
bim = importlib.util.module_from_spec(importlib.util.spec_from_loader("bimcli", _l))
_l.exec_module(bim)


class Depot(unittest.TestCase):
    def setUp(self):
        self.doc, self.chemins, ids = None, set(), iter(f"n{i}" for i in range(1, 99))
        bim.gh, bim.repo = self.gh, lambda: "essai/bim-data"
        bim.now_ms, bim.new_id = lambda: 1_700_000_001_000, lambda: next(ids)

    def gh(self, *args, body=None):
        self.chemins.add(next(a for a in args if a.startswith("repos/")))
        if "PUT" in args:
            self.doc = json.loads(base64.b64decode(json.loads(body)["content"]))
            return 0, "{}", ""
        if self.doc is None:
            return 1, "Not Found", "HTTP 404"
        return 0, json.dumps({"sha": "x", "content": base64.b64encode(json.dumps(self.doc).encode()).decode()}), ""

    def bim(self, *args):
        sortie, argv = io.StringIO(), sys.argv
        sys.argv = ["bim", *args]
        try:
            with contextlib.redirect_stdout(sortie):
                bim.main()
        finally:
            sys.argv = argv
        return sortie.getvalue()

    def test_plusieurs_champs_d_un_coup(self):
        self.bim("note", "Numéro : 123 456", "Adresse : 1 rue de l'Exemple", "--dossier", "Société")
        self.bim("note", "Déjà supprimée : x")
        attendu = json.loads((ICI / "depot.json").read_text(encoding="utf-8"))
        attendu.pop("_")
        self.assertEqual(self.doc, attendu)
        self.assertEqual(self.chemins, {"repos/essai/bim-data/contents/depot.json"})
        self.assertIn("Société · Adresse", self.bim("note"))

    def test_reposer_corrige_sans_doubler(self):
        self.bim("note", "Numéro : 1", "--dossier", "Société")
        self.bim("note", "numéro : 2 : 3", "--dossier", "société")
        self.assertEqual([(n["titre"], n["texte"]) for n in self.doc["notes"]], [("Numéro", "2 : 3")])

    def test_texte_long(self):
        with tempfile.NamedTemporaryFile("w", suffix=".txt", encoding="utf-8") as f:
            f.write("Ligne 1 : a\nLigne 2")
            f.flush()
            self.bim("note", "--titre", "Un texte", "--fichier", f.name)
        self.assertEqual((self.doc["notes"][0]["titre"], self.doc["notes"][0]["texte"]), ("Un texte", "Ligne 1 : a\nLigne 2"))

    def test_jamais_de_secret_ni_de_note_sans_titre(self):
        for args in (["Banque : x", "--dossier", "Mots de passe"], ["Clé : x", "--dossier", "jetons"], [" : x"]):
            with self.assertRaises(SystemExit):
                self.bim("note", *args)
        self.assertIsNone(self.doc)


if __name__ == "__main__":
    r = unittest.main(exit=False, verbosity=0).result
    print("OK" if r.wasSuccessful() else "ÉCHEC")
    sys.exit(not r.wasSuccessful())
