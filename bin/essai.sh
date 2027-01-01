#!/bin/zsh
# Construit une version à faire valider, isolée des vraies données : build/essai, servie sur le
# port 8795 (entrée « bim-essai » de launch.json), sur 127.0.0.1 seulement : la copie y vide le navigateur à chaque
# construction, alors « localhost » renvoie à l'adresse de Marouane (bin/local.sh), où sa liaison reste.
# À supprimer une fois la version publiée.
set -e -o pipefail
cd "$(dirname "$0")/.."; export PATH="$HOME/development/flutter/bin:$PATH"
flutter build web --release --output build/essai-web < /dev/null | tail -2
(cd bureau && npx vite build --outDir ../build/essai-bureau --emptyOutDir < /dev/null 2>&1 | tail -1)
mkdir -p build/essai/bureau
rsync -a --delete --exclude bureau --exclude _essai.json --exclude _google.json build/essai-web/ build/essai/
rsync -a --delete build/essai-bureau/ build/essai/bureau/
rm -rf build/essai-web build/essai-bureau
python3 -B - <<'E'
import datetime, importlib.machinery, importlib.util, json, sys, time
sys.dont_write_bytecode = True
l=importlib.machinery.SourceFileLoader('b','bin/bim'); m=importlib.util.module_from_spec(importlib.util.spec_from_loader('b',l)); l.exec_module(m)
json.dump(m.read("backlog.json"), open('build/essai/_essai.json','w'), ensure_ascii=False)
J=datetime.date.today(); d=lambda n:(J+datetime.timedelta(days=n)).isoformat()
ag=[{"id":"aaaa1111","nom":"Exemple : compte perso","url":"https://calendar.google.com/calendar/ical/exemple/private-0/basic.ics","updatedAt":1},
    {"id":"bbbb2222","nom":"Exemple : compte pro","url":"https://calendar.google.com/calendar/ical/exemple2/private-0/basic.ics","updatedAt":1}]
S=lambda n,h:f"{d(n)}T{h:02d}:00:00+00:00"
ev=[{"a":"bbbb2222","u":"1","d":d(0),"s":870,"e":915,"t":"Exemple · Entretien ESN","l":"12 rue de l'Exemple, Paris","v":"https://meet.google.com/","i":2},
    {"a":"aaaa1111","u":"2","d":d(0),"s":1140,"e":1200,"t":"Exemple · Réunion troupe"},
    {"a":"bbbb2222","u":"3","d":d(1),"s":600,"e":630,"t":"Exemple · Point recruteur","i":1},
    *({"a":a,"u":"4"+a,"d":d(n),"s":0,"e":1440,"t":t,"j":True} for n in (0,1) for a,t in (("aaaa1111","Jour de l'an"),("bbbb2222","New Year's Day"))),
    {"a":"aaaa1111","u":"6","d":d(0),"s":1290,"e":1380,"t":"🎭 Exemple · Spectacle","l":"8 rue Pradier, 75019 Paris"},
    {"a":"aaaa1111","u":"7","d":d(0),"s":660,"e":675,"t":"📞 Exemple · Appeler le théâtre","l":"01 23 45 67 89"},
    {"a":"bbbb2222","u":"8","d":d(1),"s":1080,"e":1200,"t":"Exemple · Répétition","l":"Studio Exemple, Paris"},
    *({"a":"aaaa1111","u":"5","o":S(n,15),"d":d(n),"s":990,"e":1050,"t":"Exemple · Muscu"} for n in range(0,60,2))]
et={"aaaa1111":{"ok":True,"nom":"x","ecrit":True},"bbbb2222":{"ok":True,"nom":"x","ecrit":True}}
ge={"refus":{"ok":False,"erreur":"Introuvable dans le Calendrier du Mac","op":"modif","t":"Exemple · Dentiste","le":int(time.time()*1000)}}
json.dump({"agendas":{"items":ag},"google":{"items":ev,"agendas":et,"gestes":ge}}, open('build/essai/_google.json','w'), ensure_ascii=False)
v=str(int(time.time()))
for p,base in (('build/essai/index.html','./'),('build/essai/bureau/index.html','../')):
    s=open(p).read()
    js=("<script>(()=>{if(location.hostname==='localhost'){location.replace('http://localhost:8798/');return}if(localStorage.getItem('essai')==='%s')return;localStorage.clear();"
        "const g=(u)=>{const x=new XMLHttpRequest();x.open('GET',u+'?'+Date.now(),false);x.send();return x.responseText};"
        "const a=g('%s_essai.json'),b=g('%s_google.json');localStorage.setItem('bim.doc',a);localStorage.setItem('flutter.doc',JSON.stringify(a));"
        "localStorage.setItem('bim.google',b);localStorage.setItem('flutter.google',JSON.stringify(b));localStorage.setItem('essai','%s')})()</script>")%(v,base,base,v)
    i=s.index('<head>')+6; open(p,'w').write(s[:i]+js+s[i:])
E
ls build/essai; curl -s -o /dev/null -w "%{http_code}\n" http://127.0.0.1:8795/bureau/
