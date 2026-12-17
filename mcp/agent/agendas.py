#!/usr/bin/env python3
"""Lit les agendas Google de Marouane et dépose leurs événements dans le dépôt de données.

Lancé toutes les 5 minutes par launchd (agent/installer-agendas.sh). Un navigateur n'a pas le
droit de lire ces adresses lui-même : c'est ce Mac qui le fait, une fois pour tous les appareils.

- `agendas.json` (écrit par l'appli, Réglages → Agendas Google) : un article par agenda, avec son
  « adresse secrète au format iCal ». Cette adresse donne accès à l'agenda : elle reste dans le
  dépôt privé, et n'est jamais écrite dans un journal.
- `google.json` (écrit ici seulement) : les événements, un par jour touché, et où en est chaque
  agenda. Réécrit seulement quand quelque chose a changé.

Lecture seule : rien n'est jamais écrit dans Google.
"""
import datetime
import importlib.machinery
import importlib.util
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from zoneinfo import ZoneInfo

from dateutil.rrule import rrulestr

ICI = os.path.dirname(os.path.abspath(__file__))
DEPOT = os.path.abspath(os.path.join(ICI, "..", ".."))
PARIS = ZoneInfo("Europe/Paris")
AVANT, APRES = 31, 180  # jours gardés derrière et devant aujourd'hui
ADRESSE = re.compile(r"^https://calendar\.google\.com/calendar/ical/([^/]+)/(?:private-[0-9a-zA-Z]+|public)/basic\.ics$")
VISIO = re.compile(r"https://(?:meet\.google\.com|[\w.-]*zoom\.us|teams\.(?:microsoft|live)\.com)/[^\s<>\"\\]+")


def lignes(texte):
    """Les lignes d'un fichier iCal, recollées : une ligne qui commence par un blanc suit la précédente."""
    out = []
    for l in texte.replace("\r\n", "\n").split("\n"):
        if l[:1] in (" ", "\t") and out:
            out[-1] += l[1:]
        elif l:
            out.append(l)
    return out


def propriete(ligne):
    """« DTSTART;TZID=Europe/Paris:2026… » → (nom, paramètres, valeur). Un « : » entre guillemets ne coupe pas."""
    m = re.match(r'^([\w-]+)((?:;[\w-]+=(?:"[^"]*"|[^;:"]*)(?:,(?:"[^"]*"|[^;:"]*))*)*):(.*)$', ligne, re.S)
    if not m:
        return "", {}, ""
    params = {k.upper(): v.strip('"') for k, v in re.findall(r';([\w-]+)=("[^"]*"|[^;:]*)', m.group(2))}
    return m.group(1).upper(), params, m.group(3)


def clair(s):
    return re.sub(r"\\([\;,nN])", lambda m: "\n" if m.group(1) in "nN" else m.group(1), s).strip()


def quand(params, v, zone):
    """Une date (journée entière) ou un instant, à l'heure de son fuseau."""
    if params.get("VALUE") == "DATE" or re.fullmatch(r"\d{8}", v):
        return datetime.datetime.strptime(v[:8], "%Y%m%d").date()
    d = datetime.datetime.strptime(v[:15], "%Y%m%dT%H%M%S")
    if v.endswith("Z"):
        return d.replace(tzinfo=datetime.timezone.utc)
    try:
        return d.replace(tzinfo=ZoneInfo(params["TZID"])) if "TZID" in params else d.replace(tzinfo=zone)
    except Exception:  # fuseau inconnu de ce Mac
        return d.replace(tzinfo=zone)


def duree(v):
    m = re.fullmatch(r"([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", v)
    if not m:
        return datetime.timedelta(0)
    s, j, h, mi, sec = (int(x or 0) for x in m.groups()[1:])
    return datetime.timedelta(weeks=s, days=j, hours=h, minutes=mi, seconds=sec)


def evenements(texte):
    """(nom de l'agenda, événements bruts) d'un fichier iCal."""
    nom, zone, out, ev, dedans = "", PARIS, [], None, 0
    for l in lignes(texte):
        k, p, v = propriete(l)
        if k == "BEGIN":
            if v == "VEVENT":
                ev = {"exdates": [], "rdates": [], "participants": []}
            elif ev is not None:
                dedans += 1  # une alarme, dans l'événement : on la saute
        elif k == "END":
            if v == "VEVENT" and ev is not None:
                if "debut" in ev:
                    out.append(ev)
                ev = None
            elif ev is not None:
                dedans -= 1
        elif ev is None:
            if k == "X-WR-CALNAME":
                nom = clair(v)
            elif k == "X-WR-TIMEZONE":
                try:
                    zone = ZoneInfo(v)
                except Exception:
                    pass
        elif dedans:
            continue
        elif k == "DTSTART":
            ev["debut"] = quand(p, v, zone)
        elif k == "DTEND":
            ev["fin"] = quand(p, v, zone)
        elif k == "DURATION":
            ev["duree"] = duree(v)
        elif k == "RRULE":
            ev["regle"] = v
        elif k in ("EXDATE", "RDATE"):
            ev["exdates" if k == "EXDATE" else "rdates"] += [quand(p, x, zone) for x in v.split(",") if x]
        elif k == "RECURRENCE-ID":
            ev["remplace"] = quand(p, v, zone)
        elif k == "ATTENDEE":
            ev["participants"].append((v.lower().replace("mailto:", ""), p.get("PARTSTAT", "")))
        elif k in ("UID", "STATUS"):
            ev[k.lower()] = v
        elif k in ("SUMMARY", "LOCATION", "DESCRIPTION", "X-GOOGLE-CONFERENCE"):
            ev[k.lower()] = clair(v)
    return nom, out


def instant(d):
    """De quoi comparer deux débuts, qu'ils soient des dates ou des instants."""
    return d.astimezone(datetime.timezone.utc).isoformat() if isinstance(d, datetime.datetime) else d.isoformat()


def passages(ev, depuis, jusque):
    """Les débuts d'un événement entre deux jours, ses répétitions comprises."""
    debut = ev["debut"]
    if "regle" not in ev and not ev["rdates"]:
        return [debut]
    entier = not isinstance(debut, datetime.datetime)
    base = datetime.datetime.combine(debut, datetime.time()) if entier else debut
    out = [debut]
    if "regle" in ev:
        regle = ev["regle"]
        if entier:  # une journée entière se répète sans fuseau, sa fin aussi
            regle = re.sub(r"UNTIL=(\d{8})(T\d{6}Z?)?", r"UNTIL=\1", regle)
        else:  # la fin d'une série à l'heure se dit en temps universel
            regle = re.sub(r"UNTIL=(\d{8})(?=;|$)", r"UNTIL=\1T235959Z", regle)
            regle = re.sub(r"UNTIL=(\d{8}T\d{6})(?=;|$)", r"UNTIL=\1Z", regle)
        a = datetime.datetime.combine(depuis, datetime.time())
        b = datetime.datetime.combine(jusque, datetime.time())
        if not entier:
            a, b = a.replace(tzinfo=PARIS), b.replace(tzinfo=PARIS)
        out = [d.date() if entier else d for d in rrulestr(regle, dtstart=base).between(a, b, inc=True)]
    sauf = {instant(x) for x in ev["exdates"]}
    vus = {}
    for d in out + ev["rdates"]:
        if instant(d) not in sauf:
            vus[instant(d)] = d
    return list(vus.values())


def par_jour(debut, long):
    """Un passage, découpé jour par jour à l'heure de Paris : (jour, minute de début, minute de fin, journée entière)."""
    if not isinstance(debut, datetime.datetime):
        for i in range(max(1, long.days)):
            yield debut + datetime.timedelta(days=i), 0, 1440, True
        return
    a = debut.astimezone(PARIS)
    b = (debut.astimezone(datetime.timezone.utc) + long).astimezone(PARIS)
    j = a.date()
    while j <= b.date():
        s = a.hour * 60 + a.minute if j == a.date() else 0
        e = b.hour * 60 + b.minute if j == b.date() else 1440
        if e > s or j == a.date():
            yield j, s, max(e, s), s == 0 and e == 1440
        j += datetime.timedelta(days=1)


def lire(ident, compte, texte, aujourdhui):
    """Le contenu d'un agenda → (son nom, ses articles pour google.json)."""
    depuis = aujourdhui - datetime.timedelta(days=AVANT)
    jusque = aujourdhui + datetime.timedelta(days=APRES)
    nom, evs = evenements(texte)
    # Un passage déplacé ou annulé à part remplace celui de la série.
    remplaces = {(e.get("uid"), instant(e["remplace"])) for e in evs if "remplace" in e}
    out = []
    for e in evs:
        if e.get("status") == "CANCELLED" or (compte.lower(), "DECLINED") in e["participants"]:
            continue
        entier = not isinstance(e["debut"], datetime.datetime)
        if "fin" in e:
            long = (e["fin"] - e["debut"]) if entier else (
                e["fin"].astimezone(datetime.timezone.utc) - e["debut"].astimezone(datetime.timezone.utc))
        else:
            long = e.get("duree", datetime.timedelta(days=1 if entier else 0))
        try:
            debuts = passages(e, depuis - long, jusque)
        except (ValueError, TypeError):  # règle illisible : au moins le premier jour
            debuts = [e["debut"]]
        visio = e.get("x-google-conference") or next(
            iter(VISIO.findall(f"{e.get('location', '')} {e.get('description', '')}")), "")
        for d in debuts:
            if "remplace" not in e and (e.get("uid"), instant(d)) in remplaces:
                continue
            for jour, s, f, plein in par_jour(d, long):
                if not depuis <= jour <= jusque:
                    continue
                a = {"a": ident, "d": jour.isoformat(), "s": s, "e": f, "t": e.get("summary") or "Occupé"}
                if plein:
                    a["j"] = True
                if e.get("location"):
                    a["l"] = e["location"][:200]
                if visio.startswith("https://"):
                    a["v"] = visio[:500]
                out.append(a)
    return nom, out


class MemeHote(urllib.request.HTTPRedirectHandler):
    """Ne suit pas une redirection hors de Google Agenda : l'adresse secrète n'en sort pas."""
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if urllib.parse.urlsplit(newurl)[:2] != ("https", "calendar.google.com"):
            return None
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def telecharger(url):
    req = urllib.request.Request(url, headers={"User-Agent": "bim"})
    with urllib.request.build_opener(MemeHote).open(req, timeout=30) as r:
        return r.read(20_000_000).decode("utf-8", "replace")


def relever(agendas, ancien, aujourdhui, telecharger=telecharger):
    """Le nouveau contenu de google.json. Un agenda qui ne répond pas garde ses événements d'avant."""
    etats, items = {}, []
    for ag in sorted((a for a in agendas if not a.get("deleted")), key=lambda a: a["id"]):
        ident, url = ag["id"], str(ag.get("url") or "")
        m = ADRESSE.match(url)
        try:
            if not m:
                raise ValueError("Adresse non reconnue")
            nom, lus = lire(ident, urllib.parse.unquote(m.group(1)), telecharger(url), aujourdhui)
            etats[ident] = {"ok": True, "nom": nom}
        except Exception as e:  # sans l'adresse, jamais : elle ouvre l'agenda
            code = getattr(e, "code", None)
            dit = ("Google ne reconnaît plus cette adresse" if code in (401, 403, 404)
                   else "Adresse non reconnue" if isinstance(e, ValueError) and not m
                   else "Agenda illisible pour l'instant")
            etats[ident] = {"ok": False, "erreur": dit}
            avant = (ancien.get("agendas") or {}).get(ident) or {}
            if avant.get("nom"):
                etats[ident]["nom"] = avant["nom"]
            lus = [x for x in ancien.get("items") or [] if x.get("a") == ident]
        items += lus
    items.sort(key=lambda x: (x["d"], x["s"], x["e"], x["t"], x["a"]))
    return {"v": 1, "agendas": etats, "items": items}


def main():
    charge = importlib.machinery.SourceFileLoader("bim_cli", os.path.join(DEPOT, "bin", "bim"))
    bim = importlib.util.module_from_spec(importlib.util.spec_from_loader("bim_cli", charge))
    sys.dont_write_bytecode = True
    charge.exec_module(bim)
    agendas = bim.read("agendas.json").get("items") or []
    ancien = bim.read("google.json")
    if not agendas and not ancien.get("items"):
        return
    neuf = relever(agendas, ancien, datetime.datetime.now(PARIS).date())
    if neuf == ancien:
        return

    def op(doc):
        doc.clear()
        doc.update(neuf)
    bim.change(op, "bim : agendas Google", "google.json")
    print(datetime.datetime.now().isoformat(timespec="seconds"),
          f"{len(neuf['items'])} événements,", sum(e["ok"] for e in neuf["agendas"].values()), "agenda(s) lu(s)")


if __name__ == "__main__":
    main()
