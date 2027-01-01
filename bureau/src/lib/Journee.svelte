<script>
  // Today : la journée, heure par heure. Les tâches et l'agenda ne font qu'une liste : chaque ligne a son heure et
  // se coche. On prend une ligne et on la pose à une autre heure ; un clic sur son heure ouvre le choix précis ; à
  // droite, le calendrier la met un autre jour, cette fois-ci seulement. En tête, ce qui n'a pas encore d'heure, et le
  // compte des huit heures. Une ligne reste basse : sa poignée de durée ne vient qu'au survol. Même liste que
  // lib/journee.dart.
  import Icone from './Icone.svelte';
  import Pastille from './Pastille.svelte';
  import Plus from './Plus.svelte';
  import Huit from './Huit.svelte';
  import Heure from './Heure.svelte';
  import Decaler from './Decaler.svelte';
  import { app, saveUi, hm, repeats, toggleReminder, removeReminder, changeEvent } from './store.svelte.js';
  import { refusals, hush, colorOf } from './google.svelte.js';
  import { lookColor, reminderLook, telUrl } from './types.js';
  import { etirable, dur, placee, entiere, poser as mise, ditMise, finDe, premiereDe, seCoche } from './heures.js';
  import Nom from './Nom.svelte';
  import Deplacer from './Deplacer.svelte';
  import { etirer, journee, mettre, cocherLigne, seDeplace } from './journee.js';
  // tache : la ligne d'une tâche, celle du To do, avec son heure devant. ouvrir : la fiche d'un bloc, d'un événement
  // ou d'un rappel. garder : la tâche dont les réglages sont ouverts ne s'en va pas.
  let { tache, garder = null, said, ouvrir, ajouter, idees, historique } = $props();
  const DERNIER_LIBRE = 21;

  const now = $derived(new Date(app.now));
  const m = $derived(now.getHours() * 60 + now.getMinutes());
  const tout = $derived(journee(now, garder));
  const entieres = $derived(tout.filter((x) => entiere(x) && !x.faite));
  const toutes = $derived(tout.filter((x) => !entiere(x)));
  // Ce qui est coché s'en va : on le retrouve dans l'historique.
  const reste = $derived(toutes.filter((x) => !x.faite));
  const placees = $derived(reste.filter(placee));
  // Les heures où il n'y a rien, d'ici à ce soir : de quoi voir où poser une tâche.
  const libres = $derived(!prise ? [] : Array.from({ length: 24 }, (_, h) => h).filter((h) => h >= Math.max(now.getHours(), 7) && h <= DERNIER_LIBRE
    && !toutes.some((x) => placee(x) && !(x.faite && x.debut >= h * 60)
      && (Math.floor(x.debut / 60) === h || (x.debut < (h + 1) * 60 && finDe(x) > h * 60)))));
  const suite = $derived([...placees.map((x) => ({ h: x.debut, x, k: x.cle })), ...libres.map((h) => ({ h: h * 60, x: null, k: `libre-${h}` }))]
    .sort((a, b) => a.h - b.h));
  const court = (x) => x.duree > 0 && x.debut <= m && m < finDe(x);
  const trait = $derived(placees.some(court) ? -1 : suite.findIndex((r) => r.h > m));
  const premiere = $derived(premiereDe(toutes));
  // Le premier travail aurait dû commencer : le bouton se remplit.
  const tard = $derived(!!premiere && premiere.debut + 15 < m && !toutes.some((x) => x.faite && x.travail));
  const plie = $derived((app.ui.folded ?? []).includes('today'));
  function fold() {
    const l = app.ui.folded ?? [];
    app.ui.folded = plie ? l.filter((x) => x !== 'today') : [...l, 'today'];
    saveUi();
  }
  const jour = new Intl.DateTimeFormat('fr-FR', { weekday: 'short', day: 'numeric' });
  const cap = (s) => s[0].toUpperCase() + s.slice(1);
  const h2 = (n) => `${String(Math.floor(n / 60)).padStart(2, '0')}:${String(n % 60).padStart(2, '0')}`;
  const couleur = (x) => (x.sorte === 'google' && x.sujet === 'evenement' ? colorOf(x.fiche.a) : lookColor(sujet(x)));
  const sujet = (x) => (x.sorte === 'rappel' ? reminderLook(x.fiche) : x.sujet);

  let regle = $state(null); // la ligne dont on choisit l'heure
  let decale = $state(false);
  let ailleurs = $state(null); // la ligne qu'on met un autre jour
  const regler = (x) => (['google', 'bloc', 'repere'].includes(x.sorte) || x.debut === -2 ? ouvrir(x) : (regle = x));
  function cocher(x) {
    if (x.sorte !== 'rappel') return said(`Fait : ${x.nom}`, cocherLigne(x));
    const { id, date, done, lastDone } = x.fiche;
    toggleReminder(x.fiche);
    said(`Fait : ${x.nom}`, () => changeEvent(id, { date, done, lastDone }));
  }

  // ---- Déplacer une ligne : à la souris dès qu'elle bouge, au doigt après un appui long ----
  let liste = $state();
  let prise = $state(null), cible = $state(null);
  let ombre = $state({ x: 0, y: 0, w: 0 });
  let depart = null, attente = 0, defile = 0, doigt = 0, ecart = 0, laisse = false, loin = false; // loin : elle a quitté sa place

  /** L'heure sous une hauteur d'écran. Un rang qui couvre plusieurs heures se partage entre elles. */
  function heureA(y) {
    const rangs = [...liste.querySelectorAll('[data-debut]')].map((el) => [Number(el.dataset.debut), el.getBoundingClientRect()]);
    let derniere = null;
    for (const [i, [debut, r]] of rangs.entries()) {
      const fin = rangs.slice(i + 1).find(([d]) => d > debut)?.[0] ?? Math.max(debut + 60, (DERNIER_LIBRE + 1) * 60);
      const heures = debut % 60 ? [debut] : [];
      for (let h = Math.ceil(debut / 60) * 60; h < fin; h += 60) heures.push(h);
      if (!heures.length) heures.push(debut);
      if (y < r.bottom) return Math.min(23 * 60, heures[Math.floor(Math.min(.999, Math.max(0, (y - r.top) / r.height)) * heures.length)]);
      derniere = heures.at(-1);
    }
    return derniere == null ? null : Math.min(derniere, 23 * 60);
  }
  /** L'heure qu'elle y prendrait. */
  const prend = $derived(prise && cible != null && cible !== prise.debut ? mise(toutes, prise, cible).heure : cible);
  /** Le rang visé : le dernier qui commence avant l'heure visée. */
  const vise = $derived(prise && cible != null ? suite.filter((r) => r.h <= cible).at(-1)?.k : null);

  let taille = $state(null);
  function saisir(e,x) {
    e.stopPropagation();
    if (prise || e.button || !e.isPrimary) return;
    e.currentTarget.setPointerCapture(e.pointerId);
    taille = {x, y:e.clientY, id:e.pointerId, minutes:x.duree};
  }
  function allonger(e) {
    if (taille?.id === e.pointerId)
      taille.minutes = Math.max(15, taille.x.duree + 15 * Math.round((e.clientY - taille.y)/14));
  }
  function appliquer(x,n) {
    if (n === x.duree) return;
    const undo = etirer(x,now,n);
    if (undo) said(x.nom + ' · ' + dur(n),undo);
    else said('Durée impossible. Vérifie les rendez-vous et la fin de journée.');
  }
  function poser(e) {
    if (taille?.id !== e.pointerId) return;
    const {x,minutes} = taille;
    taille = null;
    appliquer(x,minutes);
  }
  function appui(e, x) {
    if (e.button || !e.isPrimary || e.target.closest('input, a, .body') || ['google', 'repere'].includes(x.sorte) || x.debut === -2) return;
    const el = e.currentTarget;
    depart = { x, el, id: e.pointerId, px: e.clientX, py: e.clientY, souris: e.pointerType === 'mouse' };
    doigt = e.clientY;
    if (!depart.souris) attente = setTimeout(prendre, 420);
  }
  function prendre() {
    const r = depart.el.getBoundingClientRect();
    ecart = depart.py - r.top;
    prise = depart.x;
    cible = depart.x.debut;
    loin = false;
    ombre = { x: r.left, y: doigt - ecart, w: r.width };
    getSelection()?.removeAllRanges();
    defile = setInterval(defiler, 16);
    viser();
  }
  function viser() {
    ombre.y = doigt - ecart;
    // Tenue sans bouger, elle garde son heure.
    loin ||= Math.abs(doigt - depart.py) > 5;
    if (loin) cible = heureA(doigt) ?? cible;
  }
  function bouge(e) {
    if (!depart || e.pointerId !== depart.id) return;
    doigt = e.clientY;
    const ecarte = Math.hypot(e.clientX - depart.px, e.clientY - depart.py);
    if (!prise) {
      if (depart.souris && ecarte > 6) prendre();
      else if (!depart.souris && ecarte > 9) lacher(false); // il fait défiler la page
      return;
    }
    viser();
  }
  // Au doigt, la page ne défile pas pendant qu'on tient une ligne.
  $effect(() => {
    if (!prise) return;
    const tenir = (e) => e.preventDefault();
    document.addEventListener('touchmove', tenir, { passive: false });
    return () => document.removeEventListener('touchmove', tenir);
  });
  /** Près d'un bord, la liste défile sous la main. */
  function defiler() {
    const vue = liste?.closest('.scroll');
    if (!vue) return;
    const r = vue.getBoundingClientRect();
    const pas = (doigt < r.top + 70 ? doigt - r.top - 70 : doigt > r.bottom - 90 ? doigt - r.bottom + 90 : 0) / 9;
    if (!pas) return;
    vue.scrollTop += pas;
    viser();
  }
  function lacher(garder = true) {
    clearTimeout(attente);
    clearInterval(defile);
    const x = prise, h = cible;
    depart = null;
    if (!x) return;
    prise = cible = null;
    laisse = true; // le clic qui suit n'ouvre rien
    setTimeout(() => (laisse = false));
    if (!garder || h == null || !loin) return;
    const toujours = (x.tache && repeats(x.tache) && x.debut == null) || !!x.fiche?.repeat;
    const fait = mettre(x, now, h);
    if (fait) said(ditMise(fait, x.nom, { toujours: toujours && fait.heure === h }), fait.undo);
  }
</script>

<svelte:window onpointermove={bouge} onpointerup={(e) => depart?.id === e.pointerId && lacher()} onpointercancel={(e) => depart?.id === e.pointerId && lacher(false)}
  onkeydown={(e) => {if(e.key === 'Escape'){taille = null; if(prise) lacher(false);}}}
  onclickcapture={(e) => laisse && (e.preventDefault(), e.stopPropagation())} />

{#snippet heure(x)}
  <div class="cadran">
  <button class="h" onclick={() => regler(x)} title={placee(x) ? "Changer l'heure" : x.debut === null ? "Choisir l'heure" : null}
    aria-label={placee(x) ? `${hm(x.debut)}, changer l'heure` : "Choisir l'heure"}>
    {#if x.debut === null}<span class="ou"><Icone k="more_time" /></span>
    {:else if x.debut === -2}<small class="red">Retard</small>
    {:else}<b class:passe={finDe(x) <= m && x.debut < m}>{h2(x.debut)}</b>{/if}
  </button>
  {#if etirable(x)}
    <button class="tirer" class:prise={taille?.x.cle === x.cle} title="Glisser pour ajuster la durée" aria-label={'Durée de ' + x.nom}
      onpointerdown={(e)=>saisir(e,x)} onpointermove={allonger} onpointerup={poser}
      onlostpointercapture={()=>taille=null} onpointercancel={()=>taille=null}
      onclick={(e)=>{e.stopPropagation(); if(!e.detail) regler(x);}}
      onkeydown={(e)=>{if(['ArrowUp','ArrowDown'].includes(e.key)){e.preventDefault(); appliquer(x,Math.max(15,x.duree+(e.key==='ArrowDown'?15:-15)));}}}>
      <i>{taille?.x.cle===x.cle ? dur(taille.minutes) : ''}</i>
    </button>
  {/if}
  </div>
{/snippet}

{#snippet autreJour(x)}
  {#if seDeplace(x)}<button class="cal" onclick={() => (x.sorte === 'google' ? ouvrir(x, true) : (ailleurs = x))}
    title="Mettre un autre jour" aria-label="Mettre un autre jour : {x.nom}"><Icone k="calendar_month" /></button>
  {:else}<span class="cal"></span>{/if}
{/snippet}

{#snippet uneLigne(x)}
  <div class="rang" class:on={placee(x) && court(x)} class:tenue={prise?.cle === x.cle} class:visee={vise === x.cle && prise?.cle !== x.cle}
    data-debut={placee(x) ? x.debut : null} style="--c: {couleur(x)}" onpointerdown={(e) => appui(e, x)} role="presentation">
    {#if x.tache}
      {#snippet avant()}{@render heure(x)}{/snippet}
      {#snippet apres()}{@render autreJour(x)}{/snippet}
      {@render tache(x.tache, avant, placee(x) ? x.duree : 0, apres)}
    {:else}
      <div class="ligne">
        {@render heure(x)}
        {#if seCoche(x)}<button class="check" onclick={() => cocher(x)} title="Fait" aria-label="Fait : {x.nom}">○</button>{:else}<span class="check"></span>{/if}
        <button class="qui" onclick={() => (x.sorte === 'rappel' ? ouvrir(x) : regler(x))}>
          <Pastille k={sujet(x)} c={couleur(x)} />
          <span class="noms"><Nom duree={placee(x) ? x.duree : 0}>{x.nom}</Nom>{#if x.detail}<small>{x.detail}</small>{/if}</span>
        </button>
        {#if x.fiche?.tel}<a class="tel" href={telUrl(x.fiche.tel)} title="Appeler {x.fiche.tel}"><Icone k="call" /></a>{/if}
        {#if x.sorte === 'rappel'}<button class="x" onclick={() => removeReminder(x.fiche)} aria-label="Supprimer le rappel" title="Supprimer">×</button>{/if}
        {@render autreJour(x)}
      </div>
    {/if}
  </div>
{/snippet}

<section class="card" class:glisse={prise}>
  <div class="top">
    <button class="name" onclick={fold} aria-expanded={!plie} title={plie ? 'Ouvrir' : 'Refermer'}>
      <b><Icone k="wb_sunny" c="var(--accent)" /> Today</b><span class="count">{cap(jour.format(now))}</span></button>
    <button class="library" onclick={idees} aria-label="Idées" title="Toutes les idées et archives"><Icone k="lightbulb" c="#e9a217" /> <span>Idées</span></button>
    <!-- Ce qui dure toute la journée (Jour de l'an, congés) : à lire, rien à y faire. Un clic ouvre sa fiche. -->
    {#if entieres.length}<span class="entiers">{#each entieres as x (x.cle)}
      <button style="--c: {couleur(x)}" onclick={() => ouvrir(x)} title={x.nom}><Icone k={x.sujet} c={couleur(x)} /> <span>{x.nom}</span></button>
    {/each}</span>{/if}
    <!-- L'historique : tout ce qui a quitté la liste, jour par jour. -->
    <button class="tool" onclick={historique} title="Historique" aria-label="Historique"><Icone k="history" /></button>
    <button class="tool" onclick={fold} aria-label={plie ? 'Ouvrir' : 'Refermer'}>{plie ? '▾' : '▴'}</button>
    <Plus tip="Nouvelle tâche du jour" color="var(--accent)" ink="var(--on-accent)" onclick={() => ajouter(null)} />
  </div>
  {#snippet bouton()}<button class="decaler" class:plein={tard} onclick={() => (decale = true)}><Icone k="update" /> Décaler</button>{/snippet}
  <Huit lignes={toutes} jour={now} action={premiere ? bouton : null} {said} {ouvrir} />
  <!-- Un changement que Google a refusé : dit une fois, il le ferme quand il l'a lu. -->
  {#each refusals() as r (r.id)}
    <p class="refus"><Icone k="warning" c="var(--p0)" /> <span>« {r.t} » n'a pas été {r.op === 'ajout' ? 'ajouté' : r.op === 'suppr' ? 'supprimé' : 'modifié'} dans
      Google. {r.erreur}.</span><button onclick={() => hush(r.id)} title="J'ai lu" aria-label="J'ai lu">×</button></p>
  {/each}
  {#if !plie}
    {#each reste.filter((x) => !placee(x)) as x (x.cle)}{@render uneLigne(x)}{/each}
    <div bind:this={liste}>
      {#each suite as r, i (r.k)}
        {#if i === trait}<div class="la" aria-hidden="true"></div>{/if}
        {#if r.x}{@render uneLigne(r.x)}
        {:else}<button class="libre" class:visee={vise === r.k} data-debut={r.h} onclick={() => ajouter(r.h)}
          title="Ajouter à {hm(r.h)}" aria-label="{hm(r.h)} libre, ajouter une tâche"><span>{h2(r.h)}</span><Icone k="add" /></button>{/if}
      {/each}
    </div>
    {#if !reste.length && !libres.length}<p class="vide">{toutes.length ? "Tout est fait pour aujourd'hui." : "Rien de prévu aujourd'hui."}</p>{/if}
  {/if}
</section>

{#if prise}
  <div class="ombre" style="left: {ombre.x}px; top: {ombre.y}px; width: {ombre.w}px" aria-hidden="true">
    <b>{prend == null ? '…' : h2(prend)}</b><Pastille k={sujet(prise)} c={couleur(prise)} /><span>{prise.nom}</span></div>
{/if}
{#if regle}{#key regle}<Heure x={regle} jour={now} close={() => (regle = null)} {said} />{/key}{/if}
{#if ailleurs}{#key ailleurs}<Deplacer x={ailleurs} close={() => (ailleurs = null)} {said} />{/key}{/if}
{#if decale}<Decaler jour={now} close={() => (decale = false)} {said} />{/if}

<style>
  .cadran { position: relative; flex: none; width: 60px; }
  /* La poignée de la durée : au bas de l'heure, sans rien prendre en hauteur. Elle vient quand on survole la ligne. */
  .tirer { position: absolute; z-index: 1; left: 0; right: 0; bottom: -4px; height: 13px; display: grid; place-items: center;
           touch-action: none; user-select: none; cursor: ns-resize; opacity: 0; }
  .tirer i { min-width: 24px; height: 3.5px; border-radius: 99px; background: var(--sub); }
  .rang:hover .tirer, .tirer:focus-visible, .tirer.prise { opacity: 1; }
  .tirer:hover i { background: var(--accent); }
  .tirer.prise i { height: auto; padding: 2px 8px; font-style: normal; font-size: 12.5px; line-height: 1.3; font-weight: 800; white-space: nowrap;
                   background: var(--accent); color: var(--on-accent); }
  /* Au doigt, pas de survol : elle se voit toujours, un peu plus haute. */
  @media (hover: none) { .cadran:has(.tirer) .h { padding-bottom: 12px; min-height: 44px; } .tirer { height: 20px; opacity: 1; } }
  .cal { flex: none; display: grid; place-items: center; width: 30px; height: 30px; border-radius: 50%; font-size: 17px; line-height: 1; color: var(--sub); }
  button.cal:hover, button.cal:focus-visible { color: #8b5cf6; background: color-mix(in srgb, #8b5cf6 16%, transparent); }

  .card { border: 1px solid var(--line); border-radius: 16px; overflow: hidden; background: var(--card); flex: none; padding: 10px 10px 13px 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, .04); }
  .glisse { cursor: grabbing; user-select: none; }
  .glisse * { cursor: grabbing; }
  .top { display: flex; align-items: center; gap: 4px; padding: 6px 8px 6px 14px; background: var(--soft); }
  .name { flex: 0 0 auto; display: flex; align-items: center; gap: 9px; padding: 4px 0; text-align: left; }
  .count { font-weight: 800; color: var(--sub); white-space: nowrap; }
  .library { display: flex; align-items: center; gap: 3px; flex: none; margin: 0 auto 0 6px; padding: 7px 9px; min-height: 36px; border: 1px solid #dca52775; border-radius: 12px; background: #fbbf241a; font-weight: 700; font-size: 13px; }
  .entiers { flex: 1; min-width: 0; display: flex; gap: 6px; padding: 0 6px; }
  .entiers button { display: flex; align-items: center; gap: 6px; min-width: 0; padding: 6px 12px 6px 10px; border-radius: 99px; font-size: 13.5px; line-height: 1.2; font-weight: 700;
                    background: color-mix(in srgb, var(--c) 13%, var(--card)); }
  .entiers button:hover { background: color-mix(in srgb, var(--c) 24%, var(--card)); }
  .entiers button span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  /* Pas la place à côté du titre : au-dessus, sur leur propre ligne. */
  @media (max-width: 620px) { .top { flex-wrap: wrap; } .entiers { order: -1; flex: 1 0 100%; flex-wrap: wrap; padding: 4px 0; } }
  .tool { font-size: 16px; line-height: 1; padding: 6px 7px; border-radius: 8px; }
  .tool:hover { background: color-mix(in srgb, var(--ink) 8%, transparent); }
  @media (max-width: 420px) { .library span { display: none; } .top { padding: 5px 3px; gap: 2px; } .tool { padding: 6px; } }
  .decaler { display: flex; align-items: center; gap: 6px; padding: 6px 12px; border: 1.5px solid var(--line); border-radius: 99px; font-size: 13.5px; font-weight: 800; background: var(--card); }
  .decaler:hover { border-color: var(--accent); }
  .decaler.plein { border-color: var(--accent); background: var(--accent); color: var(--on-accent); }
  .rang { position: relative; -webkit-touch-callout: none; }
  .rang.on { background: color-mix(in srgb, var(--c) 12%, transparent); box-shadow: inset 4px 0 0 var(--c); }
  .rang.tenue { opacity: .3; }
  .rang.visee, .libre.visee { background: color-mix(in srgb, var(--accent) 28%, transparent); }
  .ligne { display: flex; align-items: center; gap: 8px; padding: 2px 8px 2px 4px; border-top: 1px solid var(--line); }
  .h { flex: none; width: 60px; min-height: 34px; padding: 0; align-items: center; display: flex; flex-direction: column; justify-content: center; text-align: left; border-radius: 10px; }
  .h:hover { background: color-mix(in srgb, var(--sub) 12%, transparent); }
  .h b { font-size: 14px; line-height: 1.2; font-variant-numeric: tabular-nums; font-weight: 600; white-space: nowrap; }
  .h b.passe { color: var(--sub); }
  .rang.on .h b { font-weight: 800; color: var(--ink); }
  .h small { font-size: 11.5px; line-height: 1.2; font-weight: 800; color: var(--sub); white-space: nowrap; }
  .h .red { color: var(--p0); }
  .ou { font-size: 19px; line-height: 1; color: #f59e0b; }
  .check { width: 28px; height: 28px; border-radius: 50%; color: var(--c); font-size: 20px; line-height: 1; flex: none; }
  .qui { flex: 1; min-width: 0; display: flex; align-items: center; gap: 10px; padding: 2px 0; text-align: left; }
  .noms { min-width: 0; display: flex; flex-direction: column; }
  .noms small { font-size: 12.5px; line-height: 1.3; color: var(--sub); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
  .tel { text-decoration: none; font-size: 15px; }
  .x { color: var(--sub); font-size: 18px; opacity: .5; }
  .x:hover { opacity: 1; }
  .libre { width: 100%; height: 26px; display: flex; align-items: center; justify-content: space-between; padding: 0 16px 0 13px; border-top: 1px solid var(--line);
           font-size: 12.5px; font-weight: 700; color: var(--sub); }
  .libre :global(svg) { opacity: .45; }
  .libre:hover { background: var(--soft); }
  .libre:hover :global(svg) { opacity: 1; }
  .la { position: relative; height: 0; z-index: 1; }
  .la::before { content: ''; position: absolute; left: 6px; right: 0; top: -1px; height: 2px; background: #2563eb; }
  .la::after { content: ''; position: absolute; left: 4px; top: -4px; width: 8px; height: 8px; border-radius: 50%; background: #2563eb; }
  .refus { display: flex; align-items: center; gap: 10px; margin: 0; padding: 8px 14px; font-size: 13.5px; border-top: 1px solid var(--line); }
  .refus span { flex: 1; }
  .refus button { font-size: 18px; color: var(--sub); padding: 0 8px; }
  .vide { margin: 0; padding: 12px 14px; color: var(--sub); font-size: 13.5px; line-height: 1.45; }
  .ombre { position: fixed; z-index: 40; display: flex; align-items: center; gap: 10px; padding: 7px 12px 7px 8px; pointer-events: none;
           background: var(--card); border: 2px solid var(--accent); border-radius: 14px; box-shadow: 0 12px 34px rgba(0, 0, 0, .28); }
  .ombre b { min-width: 62px; padding: 6px 10px; border-radius: 10px; text-align: center; font-size: 16px; font-weight: 900; background: var(--accent); color: var(--on-accent); }
  .ombre span { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; font-weight: 700; }
</style>
