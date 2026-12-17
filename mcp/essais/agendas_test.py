"""Essais de la lecture des agendas Google : /usr/bin/python3 mcp/essais/agendas_test.py"""
import datetime
import os
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "agent"))
import agendas as A  # noqa: E402

JOUR = datetime.date(2026, 12, 17)
URL = "https://calendar.google.com/calendar/ical/moi%40exemple.fr/private-abc123/basic.ics"


def ics(*evs):
    corps = "\r\n".join("BEGIN:VEVENT\r\n" + e.strip().replace("\n", "\r\n") + "\r\nEND:VEVENT" for e in evs)
    return f"BEGIN:VCALENDAR\r\nX-WR-CALNAME:Moi\r\nX-WR-TIMEZONE:Europe/Paris\r\n{corps}\r\nEND:VCALENDAR\r\n"


def lus(*evs):
    return A.lire("x", "moi@exemple.fr", ics(*evs), JOUR)[1]


class Essais(unittest.TestCase):
    def test_un_entretien_a_l_heure_de_paris(self):
        r = lus("UID:1\nDTSTART:20261218T130000Z\nDTEND:20261218T134500Z\nSUMMARY:Entretien\\, ESN\nLOCATION:12 rue X\n"
                "DESCRIPTION:Lien https://meet.google.com/abc-defg-hij\\nMerci\nBEGIN:VALARM\nDESCRIPTION:non\nEND:VALARM")
        self.assertEqual(r, [{"a": "x", "d": "2026-12-18", "s": 14 * 60, "e": 14 * 60 + 45, "t": "Entretien, ESN",
                              "l": "12 rue X", "v": "https://meet.google.com/abc-defg-hij"}])

    def test_ligne_coupee(self):
        self.assertEqual(lus("UID:1\nDTSTART:20261218T130000Z\nSUMMARY:Un titre tr\n ès long")[0]["t"], "Un titre très long")

    def test_journee_entiere_sur_deux_jours(self):
        r = lus("UID:1\nDTSTART;VALUE=DATE:20261224\nDTEND;VALUE=DATE:20261226\nSUMMARY:Congés")
        self.assertEqual([(x["d"], x["j"]) for x in r], [("2026-12-24", True), ("2026-12-25", True)])

    def test_un_evenement_qui_passe_minuit(self):
        r = lus("UID:1\nDTSTART;TZID=Europe/Paris:20261218T220000\nDTEND;TZID=Europe/Paris:20261219T010000\nSUMMARY:Soirée")
        self.assertEqual([(x["d"], x["s"], x["e"]) for x in r], [("2026-12-18", 1320, 1440), ("2026-12-19", 0, 60)])

    def test_serie_avec_une_absence_et_un_passage_deplace(self):
        r = lus("UID:s\nDTSTART;TZID=Europe/Paris:20261201T090000\nDTEND;TZID=Europe/Paris:20261201T093000\n"
                "RRULE:FREQ=WEEKLY;BYDAY=TU;UNTIL=20270105T225959Z\nEXDATE;TZID=Europe/Paris:20261222T090000\nSUMMARY:Point",
                "UID:s\nRECURRENCE-ID;TZID=Europe/Paris:20261229T090000\nDTSTART;TZID=Europe/Paris:20261230T110000\n"
                "DTEND;TZID=Europe/Paris:20261230T113000\nSUMMARY:Point décalé")
        self.assertEqual([(x["d"], x["s"], x["t"]) for x in sorted(r, key=lambda x: x["d"])], [
            ("2026-12-01", 540, "Point"), ("2026-12-08", 540, "Point"), ("2026-12-15", 540, "Point"),
            ("2026-12-30", 660, "Point décalé"), ("2027-01-05", 540, "Point")])

    def test_l_heure_tient_au_changement_d_heure(self):
        r = lus("UID:s\nDTSTART;TZID=Europe/Paris:20260901T090000\nDTEND;TZID=Europe/Paris:20260901T100000\n"
                "RRULE:FREQ=MONTHLY;BYDAY=1TU\nSUMMARY:Mensuel")
        self.assertEqual({x["s"] for x in r}, {540})
        self.assertIn("2027-04-06", [x["d"] for x in r])

    def test_anniversaire_chaque_annee(self):
        r = lus("UID:s\nDTSTART;VALUE=DATE:20200110\nDTEND;VALUE=DATE:20200111\nRRULE:FREQ=YEARLY\nSUMMARY:Anniversaire")
        self.assertEqual([x["d"] for x in r], ["2027-01-10"])

    def test_annule_ou_refuse_n_apparait_pas(self):
        self.assertEqual(lus("UID:1\nDTSTART:20261218T130000Z\nSTATUS:CANCELLED\nSUMMARY:X",
                             "UID:2\nDTSTART:20261218T130000Z\nATTENDEE;CN=\"Moi: ici\";PARTSTAT=DECLINED:mailto:moi@exemple.fr\nSUMMARY:Y"), [])

    def test_un_agenda_en_panne_garde_ses_evenements(self):
        bon = [{"id": "x", "url": URL}]
        un = A.relever(bon, {}, JOUR, lambda u: ics("UID:1\nDTSTART:20261218T130000Z\nSUMMARY:A"))
        self.assertEqual((un["agendas"], len(un["items"])), ({"x": {"ok": True, "nom": "Moi"}}, 1))

        def panne(u):
            raise OSError(u)
        deux = A.relever(bon, un, JOUR, panne)
        self.assertEqual(deux["items"], un["items"])
        self.assertFalse(deux["agendas"]["x"]["ok"])
        self.assertNotIn("private", str(deux))
        self.assertEqual(A.relever([{**bon[0], "deleted": True}], un, JOUR, panne)["items"], [])

    def test_seules_les_adresses_de_google_sont_lues(self):
        def non(u):
            raise AssertionError("ne doit pas être appelé")
        for u in ("http://calendar.google.com/calendar/ical/a/public/basic.ics", "https://ailleurs.fr/calendar/ical/a/public/basic.ics", ""):
            self.assertFalse(A.relever([{"id": "x", "url": u}], {}, JOUR, non)["agendas"]["x"]["ok"])


if __name__ == "__main__":
    unittest.main()
