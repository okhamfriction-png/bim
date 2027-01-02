import test from 'node:test';
import assert from 'node:assert/strict';
import { putBackIdea, archivedIdeas, archiveDone, ideasCount, advance, appendIdea, archiveIdea, restoreIdea, suggestions, instructions, ideas, writtenIdea, sameIdea, ideaTitle, ideaLine, dailyTitle } from './src/lib/idees.js';
const day='2026-12-24';
test('ordre priorité, effort, et stabilité des données',()=>{
 const t={meta:{idees:[{texte:'C',priorite:2},{texte:'B',priorite:0,effort:3},{texte:'A',priorite:0,effort:1},{texte:'D',priorite:3}]}};
 const original=JSON.stringify(t);
 assert.deepEqual(suggestions(t).slice(0,3).map(i=>i.texte),['A','B','C']);
 assert.equal(JSON.stringify(t),original);
});
test('seule l’idée choisie est archivée, même hors du top trois',()=>{
 const t={note:'Texte\n💡 Scène',meta:{compte:'prises'}};
 for(const text of ['Scène','B','C','D'])assert.ok(appendIdea(t,text));
 assert.equal(appendIdea(t,' Scène '),false);
 assert.equal(appendIdea(t,' '),false);
 t.meta.idees[0].etat='prevue';
 advance(t,day,false,true);
 assert.equal(suggestions(t).length,4);
 assert.equal(archiveIdea(t,'D',day),true);
 assert.equal(archiveIdea(t,'D',day),false);
 assert.equal(archiveIdea(t,'inconnue',day),false);
 assert.equal(instructions(t),'Texte');
 advance(t,day,true,true);
 assert.equal(suggestions(t).length,3);
 assert.equal(ideas(t)[3].etat,'faite');
 advance(t,day,true,false);
 assert.equal(suggestions(t).length,4);
 archiveIdea(t,'Scène',day);
 restoreIdea(t,'Scène');
 assert.equal(ideas(t)[0].etat,'prevue');
});
test('face cam, sélection multiple, contrôle et annulation',()=>{
 const t={meta:{formatIdees:'face',compte:'vidéos'}};
 for(const text of ['A','B','C']) appendIdea(t,text);
 assert.equal(archiveDone(t,['A','A'],day),false);
 assert.equal(archiveDone(t,['A','D'],day),false);
 assert.equal(archiveDone(t,['A','C'],day),true);
 assert.deepEqual(suggestions(t).map(i=>i.texte),['B']);
 advance(t,day,true,false);
 assert.equal(suggestions(t).length,3);
});
test('idée nouvelle au moment de cocher : gardée, archivée du jour, et rendue si on décoche',()=>{
 const t={meta:{formatIdees:'face',compte:'vidéos'}};
 appendIdea(t,'Oser dire bonjour');
 assert.equal(writtenIdea(t,'   '),null);
 assert.equal(writtenIdea(t,'  le  regard des autres '),'Le regard des autres');
 // Déjà dans la liste, aux majuscules près : c'est celle-là, pas un doublon.
 assert.equal(writtenIdea(t,'oser dire bonjour'),'Oser dire bonjour');
 const neuve=writtenIdea(t,'le regard des autres');
 assert.equal(appendIdea(t,neuve),true);
 assert.equal(archiveDone(t,['Oser dire bonjour',neuve],day),true);
 assert.equal(suggestions(t).length,0);
 // Déjà faite : on ne la recompte pas.
 assert.equal(sameIdea(t,'LE REGARD DES AUTRES').etat,'faite');
 assert.equal(writtenIdea(t,'LE REGARD DES AUTRES'),null);
 advance(t,day,true,false);
 assert.deepEqual(suggestions(t).map(i=>i.texte).sort(),['Le regard des autres','Oser dire bonjour']);
});
test('un sujet trop long se coupe entre deux mots, la suite reprend au mot entier',()=>{
 const i={texte:'Aborder sans être lourd : les signaux à lire avant de parler · Accroche'};
 assert.equal(ideaTitle(i),'Aborder sans être lourd : les signaux à lire avant de…');
 assert.equal(ideaLine(i),'parler · Accroche');
});
test('le titre YouTube suit l’étape de Publier, sinon le jour',()=>{
 const t={title:'YouTube long',meta:{formatIdees:'youtube',titresJour:{2:'YouTube · écrire',4:'YouTube · filmer',6:'YouTube · monter'}}};
 const samedi=new Date(2026,11,26);
 const video=(format,n,plus={})=>({status:'todo',priority:2,rank:0,meta:{video:{format}},...plus,
  subs:['Écriture','Tournage','Plans Higgsfield','Montage'].map((title,i)=>({title,done:i<n}))});
 assert.equal(dailyTitle(t,samedi),'YouTube · monter');
 assert.equal(dailyTitle(t,samedi,[video('youtube',0)]),'YouTube · écrire');
 assert.equal(dailyTitle(t,samedi,[video('short',0)]),'YouTube · monter');
 assert.equal(dailyTitle(t,samedi,[video('youtube',0,{deleted:true})]),'YouTube · monter');
 assert.equal(dailyTitle(t,samedi,[video('youtube',0),video('youtube',1,{priority:0})]),'YouTube · filmer');
 assert.equal(dailyTitle({title:'Défi impro'},samedi,[video('youtube',0)]),'Défi impro');
});
test('mise de côté : ni faite, ni comptée, et décocher la tâche ne la fait pas revenir',()=>{
 const t={meta:{}};
 appendIdea(t,'A');appendIdea(t,'B');
 t.meta.idees[1].trame={these:'Un point'};
 const avant={...ideas(t)[1]};
 assert.ok(archiveIdea(t,'B'));
 assert.equal(ideas(t)[1].realiseeLe,undefined);
 assert.match(ideas(t)[1].rangeeLe,/^\d{4}-\d\d-\d\d$/);
 advance(t,ideas(t)[1].rangeeLe,true,false);
 assert.deepEqual(archivedIdeas(t).map(i=>i.texte),['B']);
 assert.equal(writtenIdea(t,'b'),null);
 putBackIdea(t,avant);
 assert.deepEqual(ideas(t)[1],avant);
 archiveIdea(t,'B');restoreIdea(t,'B');
 assert.deepEqual(ideas(t)[1],avant);
});

test('P0 à P4, corbeille réversible et archive séparée', async () => {
 const {trashIdea, inTrash}=await import('./src/lib/idees.js');
 const t={meta:{idees:[{texte:'A',etat:'reserve',priorite:4},{texte:'B',etat:'reserve',priorite:0},{texte:'C',etat:'reserve'}]}};
 assert.deepEqual(suggestions(t).map(i=>i.texte),['B','C','A']);
 archiveIdea(t,'B',day);
 archiveIdea(t,'C');
 trashIdea(t,ideas(t)[0]);
 assert.deepEqual(archivedIdeas(t).filter(inTrash).map(i=>i.texte),['A','B']);
 assert.deepEqual(archivedIdeas(t).filter(i=>!inTrash(i)).map(i=>i.texte),['C']);
 restoreIdea(t,'A');
 assert.deepEqual(suggestions(t),[{texte:'A',etat:'reserve',priorite:4}]);
});

test('plusieurs idées cochées : chacune compte, sauf quand la tâche compte des gens', () => {
 assert.equal(ideasCount({meta:{formatIdees:'story'}}),true);
 assert.equal(ideasCount({meta:{compte:'stories'}}),true);
 assert.equal(ideasCount({meta:{compte:'vidéos'}}),true);
 for (const compte of ['conversations','participants','approches']) assert.equal(ideasCount({meta:{compte}}),false);
 assert.equal(ideasCount({meta:{compte:'vidéos'},subs:[{title:'Vidéo 1'}]}),false);
});
