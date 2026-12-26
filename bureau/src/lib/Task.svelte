<script>
  import Pastille from './Pastille.svelte';
  import Icone from './Icone.svelte';
  import GrilleIcones from './GrilleIcones.svelte';
  import { tick } from 'svelte';
  import {
    PRIO, prioOf, setPrio, CATS, unitsLabel, dateOf, catOf, unitPoints, ownPoints, setOwnPoints, typePointsOf,
    repeatOf, setRepeat, repeatLabel, flipDay,
    complete, reopen, toggleSub, subDoneOn, addSub, removeSub, renameSub, duplicate, remove, touch, whole, setPrise, priseSummary, noted, kindOf, BLOCK_FIELDS, blockSummary, hasData, setSubField,
  } from './store.svelte.js';
  import Note from './Note.svelte';
  import { TYPE_ORDER, TYPES, lookOf, typeOf, typeName } from './types.js';

  // `bare` : la fiche seule, sans sa ligne, posée sous une tâche dépliée de l'ordre du jour.
  let { t, drag = true, bare = false, onclose = null } = $props();
  let open = $state(false);
  let looking = $state(false); // le choix de l'icône est ouvert
  let editing = $state(false); // descriptif : édition tant que le champ a le focus
  let reading = $state(false); // descriptif en plein écran, pour relire à voix haute
  let area = $state(null);

  /** Le champ grandit avec son texte : 4 lignes au moins, 70 % de la fenêtre au plus. */
  function autogrow(node) {
    const fit = () => {
      const cs = getComputedStyle(node);
      const line = parseFloat(cs.lineHeight) || 20;
      const edges =
        parseFloat(cs.paddingTop) + parseFloat(cs.paddingBottom) +
        parseFloat(cs.borderTopWidth) + parseFloat(cs.borderBottomWidth);
      const min = line * 4 + edges;
      const max = Math.round(window.innerHeight * 0.7);
      node.style.height = 'auto';
      const want = node.scrollHeight + parseFloat(cs.borderTopWidth) + parseFloat(cs.borderBottomWidth);
      node.style.height = Math.min(max, Math.max(min, want)) + 'px';
      node.style.overflowY = want > max ? 'auto' : 'hidden';
    };
    node.fitNote = fit; // Svelte pose la valeur après l'action : on refait la mesure ensuite
    fit();
    requestAnimationFrame(fit);
    node.addEventListener('input', fit);
    window.addEventListener('resize', fit);
    return {
      destroy() {
        node.removeEventListener('input', fit);
        window.removeEventListener('resize', fit);
      },
    };
  }

  /** Un clic sur le texte en lecture repasse en édition, curseur dans le champ. */
  async function edit() {
    editing = true;
    await tick();
    area?.focus();
    area?.fitNote?.();
  }
  let sub = $state('');
  let noting = $state(-1); // bloc de rue dont on remplit le bilan
  const done = $derived(t.status === 'done');
  // « 0/3 blocs · reportée du sprint du 16 novembre (2 reports) »
  const label = $derived(
    [
      unitsLabel(t),
      t.meta?.reports && t.meta?.reporteDe
        ? `reportée du sprint du ${dateOf(t.meta.reporteDe).getDate()} ${dateOf(t.meta.reporteDe).toLocaleDateString('fr-FR', { month: 'long' })}` +
          (t.meta.reports > 1 ? ` (${t.meta.reports} reports)` : '')
        : '',
    ].filter(Boolean).join(' · '),
  );
  const REPEATS = [['', 'Une seule fois'], ['jours', 'Jours de la semaine'], ['mois', 'Chaque mois'], ['an', 'Chaque année'], ['dates', 'Dates choisies']];
  const JOURS = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
  const dayOn = (t, i) => {
    const d = t.meta?.jours;
    return Array.isArray(d) ? d.includes(i) : true;
  };
  function addDate(t, v) {
    if (!v) return;
    const d = (Array.isArray(t.meta?.dates) ? t.meta.dates : []).slice();
    if (!d.includes(v)) d.push(v);
    setRepeat(t, 'dates', { dates: d });
  }
  function dropDate(t, v) {
    const d = (Array.isArray(t.meta?.dates) ? t.meta.dates : []).filter((x) => x !== v);
    setRepeat(t, 'dates', { dates: d });
  }
  // Les semaines avec les enfants : d'autres jours, souvent du lundi au vendredi.
  const kidsSplit = (t) => Array.isArray(t.meta?.joursAvec) && t.meta.joursAvec.length > 0;
  const kidOn = (t, i) => (t.meta?.joursAvec ?? []).includes(i);
  function flipKidSplit(t) {
    if (kidsSplit(t)) t.meta = { ...(t.meta ?? {}), joursAvec: [] };
    else {
      const base = Array.isArray(t.meta?.jours) ? t.meta.jours : [1, 2, 3, 4, 5, 6, 7];
      t.meta = { ...(t.meta ?? {}), joursAvec: base.filter((d) => d <= 5) };
    }
    touch(t);
  }
  // Ce qu'elle compte en se cochant, et l'échéance d'une tâche qui court.
  function setMeta(t, key, value) {
    const m = { ...(t.meta ?? {}) };
    if (value === '' || value === 0 || value == null) delete m[key];
    else m[key] = value;
    t.meta = m;
    touch(t);
  }

  /** Change de type. L'unité que le type compte d'office (les approches d'une drague) suit,
   *  sauf si une autre a été écrite à la main. */
  function setType(t, k) {
    const u = t.meta?.compte ?? '';
    if (!u || u === TYPES[typeOf(t)].unit) setMeta(t, 'compte', TYPES[k].unit ?? '');
    setMeta(t, 'type', k);
  }

  function submitSub(e) {
    e.preventDefault();
    addSub(t, sub);
    sub = '';
  }
</script>

<svelte:window onkeydown={(e) => { if (reading && e.key === 'Escape') reading = false; }} />

<div
  class="task"
  class:done
  class:open
  class:bare
  draggable={drag && !open && !bare}
  ondragstart={(e) => {
    e.dataTransfer.setData('text/bim-task', t.id);
    e.dataTransfer.effectAllowed = 'move';
  }}
  role="listitem"
>
  {#if !bare}
  <div class="row">
    <button class="main" onclick={() => (open = !open)} title="Ouvrir la tâche">
      <Pastille {t} />
      <span class="text">
        <span class="title">{t.title}</span>
        {#if label || t.note}
          <span class="meta">{label}{label && t.note ? ' · ' : ''}{t.note ? t.note.split('\n')[0] : ''}</span>
        {/if}
      </span>
    </button>
    <span class="chip" style="background: var(--p{prioOf(t)})">{PRIO[prioOf(t)]}</span>
    <button
      class="check"
      class:on={done}
      title={done ? 'Remettre à faire' : 'Terminé'}
      aria-label={done ? 'Remettre à faire' : 'Terminé'}
      onclick={() => (done ? reopen(t) : complete(t))}
    >{done ? '✓' : ''}</button>
  </div>
  {/if}

  {#if open || bare}
    <div class="body">
      {#if t.subs?.length}
        <div class="subs">
          {#each t.subs as s, i}
            <label class="sub" class:on={subDoneOn(t, s)}>
              <input type="checkbox" checked={subDoneOn(t, s)} onchange={() => toggleSub(t, s)} />
              <input class="name" value={s.title} aria-label="Nom de la sous-tâche" title="Clique pour renommer"
                onchange={(e) => { renameSub(t, s, e.currentTarget.value); e.currentTarget.value = s.title; }}
                onkeydown={(e) => { if (e.key === 'Enter') e.currentTarget.blur(); if (e.key === 'Escape') { e.currentTarget.value = s.title; e.currentTarget.blur(); } }} />
              {#if whole(t)}
                <button class="res" class:has={noted(s)} title="Résultats de la prise"
                  onclick={(e) => { e.preventDefault(); noting = noting === i ? -1 : i; }}>
                  {priseSummary(s)}
                </button>
              {/if}
              {#if kindOf(t) === 'rue'}
                <button class="res" class:has={hasData(s)} title="Bilan du bloc"
                  onclick={(e) => { e.preventDefault(); noting = noting === i ? -1 : i; }}>
                  {hasData(s) ? blockSummary(s) || 'Noté' : 'Résultat'}
                </button>
              {/if}
              <button class="x" title="Retirer" aria-label="Retirer la sous-tâche" onclick={() => removeSub(t, s)}>×</button>
            </label>
            {#if noting === i && whole(t)}
              <div class="bilan">
                <label>Secondes tenues
                  <input type="number" min="0" value={s.data?.duree ?? ''}
                    onchange={(e) => setPrise(t, s, 'duree', e.currentTarget.value)} />
                </label>
                <label class="yes"><input type="checkbox" checked={s.data?.levierOk === true}
                  onchange={(e) => setPrise(t, s, 'levierOk', e.currentTarget.checked)} /> Levier du jour joué</label>
              </div>
            {:else if noting === i}
              <div class="bilan">
                {#each BLOCK_FIELDS as [key, label, isNum]}
                  <label class:wide={!isNum}>{label}
                    <input type={isNum ? 'number' : 'text'} min="0" value={s.data?.[key] ?? ''}
                      onchange={(e) => setSubField(t, s, key, isNum, e.currentTarget.value)} />
                  </label>
                {/each}
              </div>
            {/if}
          {/each}
        </div>
      {/if}
      <form onsubmit={submitSub}>
        <input placeholder="Ajouter une sous-tâche" bind:value={sub} />
      </form>

      <div class="grid">
        <label class="wide">Titre
          <input bind:value={t.title} onchange={() => touch(t)} />
        </label>
        <div class="wide note">
          <div class="note-head">
            <span>Descriptif</span>
            <button class="btn small" onclick={() => (reading = true)}
              title="Relire le descriptif en grand">Plein écran</button>
          </div>
          {#if editing || !t.note}
            <textarea bind:this={area} use:autogrow bind:value={t.note}
              onblur={() => { editing = false; touch(t); }}
              onchange={() => touch(t)}></textarea>
          {:else}
            <div class="note-read" role="button" tabindex="0" title="Cliquer pour modifier"
              onclick={edit} onkeydown={(e) => { if (e.key === 'Enter') edit(); }}>
              <Note text={t.note} />
            </div>
          {/if}
        </div>
        <!-- Son icône : devinée de son titre, ou choisie ici. -->
        <div class="wide">
          <button type="button" class="look" onclick={() => (looking = !looking)} aria-expanded={looking}>
            <Pastille {t} /> Changer l'icône <span>{looking ? '▴' : '▾'}</span></button>
          {#if looking}<GrilleIcones current={t.meta?.icone ?? ''} onpick={(k) => { setMeta(t, 'icone', k); looking = false; }} />{/if}
        </div>
        <label>Type
          <select value={typeOf(t)} onchange={(e) => setType(t, e.currentTarget.value)}>
            {#each TYPE_ORDER as k}<option value={k}>{typeName(k)}</option>{/each}
          </select>
        </label>
        <label>Priorité
          <select value={prioOf(t)} onchange={(e) => setPrio(t, +e.currentTarget.value)}>
            {#each PRIO as p, i}<option value={i}>{p}</option>{/each}
          </select>
        </label>
        <label>Catégorie
          <select value={catOf(t)} onchange={(e) => { t.domain = e.currentTarget.value; touch(t); }}>
            {#each CATS as c}<option>{c}</option>{/each}
          </select>
        </label>
        <label>Points <small class="hint">par sous-tâche cochée ou chose comptée</small>
          <span class="ptsrow">
            <input type="number" min="0" max="99" value={unitPoints(t)}
              onchange={(e) => setOwnPoints(t, e.currentTarget.value === '' ? null : +e.currentTarget.value)} />
            {#if ownPoints(t) != null}
              <button class="btn" type="button" onclick={() => setOwnPoints(t, null)}>Revenir à {typePointsOf(t)}</button>
            {:else}
              <small class="hint">{lookOf(t) === 'installation' ? 'Une installation ne rapporte rien' : 'Ceux de son type'}</small>
            {/if}
          </span>
        </label>
        <label>Quand elle revient
          <select value={repeatOf(t)} onchange={(e) => setRepeat(t, e.currentTarget.value)}>
            {#each REPEATS as [v, name]}<option value={v}>{name}</option>{/each}
          </select>
        </label>
        {#if repeatOf(t) === 'jours'}
          <div class="wide jours">
            {#each JOURS as j, i}
              <button class="jour" class:on={dayOn(t, i + 1)} onclick={() => flipDay(t, i + 1)}>{j}</button>
            {/each}
          </div>
        {/if}
        {#if repeatOf(t) === 'jours'}
          <div class="wide">
            <button class="jour kids" class:on={kidsSplit(t)} onclick={() => flipKidSplit(t)}>
              <Icone k="family_restroom" /> Pas les mêmes jours avec les enfants
            </button>
          </div>
          {#if kidsSplit(t)}
            <div class="wide jours">
              {#each JOURS as j, i}
                <button class="jour kid" class:on={kidOn(t, i + 1)} onclick={() => flipDay(t, i + 1, true)}>{j}</button>
              {/each}
            </div>
          {/if}
        {/if}
        {#if repeatOf(t) === 'dates'}
          <div class="wide jours">
            {#each (t.meta?.dates ?? []) as d}
              <button class="jour on" onclick={() => dropDate(t, d)}>{dateOf(d).getDate()}/{dateOf(d).getMonth() + 1} ✕</button>
            {/each}
            <input type="date" onchange={(e) => { addDate(t, e.currentTarget.value); e.currentTarget.value = ''; }} />
          </div>
        {/if}
        {#if repeatOf(t) === 'mois' || repeatOf(t) === 'an'}
          <span class="wide muted">Elle revient {repeatLabel(t)}.</span>
        {/if}
        <label>Ce qu'elle compte
          <input value={t.meta?.compte ?? ''} placeholder="approches, maximes, vidéos…"
            onchange={(e) => setMeta(t, 'compte', e.currentTarget.value.trim())} />
        </label>
        <label>Objectif par jour
          <input type="number" min="0" value={t.meta?.cible ?? ''} placeholder="—"
            onchange={(e) => setMeta(t, 'cible', Number(e.currentTarget.value) || 0)} />
        </label>
        {#if repeatOf(t) === ''}
          <label>À faire avant
            <input type="date" value={t.meta?.avant ?? ''}
              onchange={(e) => setMeta(t, 'avant', e.currentTarget.value)} />
          </label>
        {/if}
        <label class="wide">Résultat (facultatif)
          <input value={t.result ?? ''} maxlength="60" placeholder="Ex. : 2 venus"
            onchange={(e) => { t.result = e.currentTarget.value.trim(); touch(t); }} />
        </label>
      </div>
      {#if reading}
        <div class="sheet">
          <button class="sheet-bg" aria-label="Fermer le plein écran" onclick={() => (reading = false)}></button>
          <div class="sheet-in">
            <div class="sheet-head">
              <b>{t.title}</b>
              <button class="btn" onclick={() => (reading = false)}>Fermer</button>
            </div>
            <div class="sheet-text"><Note text={t.note} /></div>
          </div>
        </div>
      {/if}
      <div class="actions">
        <button class="btn" onclick={() => duplicate(t)} title="Créer une copie de cette tâche">Dupliquer</button>
        <button class="btn" onclick={() => remove(t)}>Supprimer</button>
        <button class="btn" class:primary={bare} onclick={() => (bare ? onclose?.() : (open = false))}>{bare ? 'Terminé' : 'Fermer'}</button>
      </div>
    </div>
  {/if}
</div>

<style>
  .jour.kids { min-width: 0; width: auto; padding: 6px 12px; font-size: 13px; }
  .jour.kids.on, .jour.kid.on { border-color: #ec4899; background: color-mix(in srgb, #ec4899 18%, transparent); color: var(--ink); }
  .jours {
    display: flex;
    gap: 6px;
    flex-wrap: wrap;
    align-items: center;
  }
  .jour {
    min-width: 34px;
    padding: 6px 8px;
    border-radius: 9px;
    border: 1.5px solid var(--line);
    background: none;
    color: var(--sub);
    font-weight: 800;
    cursor: pointer;
  }
  .jour.on {
    border-color: var(--accent);
    color: var(--ink);
    background: color-mix(in srgb, var(--accent) 18%, transparent);
  }
  .task { border-top: 1px solid var(--line); background: var(--card); }
  .task.bare { border-top: 0; background: none; }
  .task.bare .body { padding: 8px 0 2px; }
  .task.done:not(.open) { opacity: .55; }
  .row { display: flex; align-items: center; gap: 10px; padding: 7px 12px 7px 10px; }
  .main { display: flex; align-items: center; gap: 10px; flex: 1; min-width: 0; text-align: left; }
  .text { display: flex; flex-direction: column; min-width: 0; }
  .title { font-weight: 700; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .done .title { text-decoration: line-through; }
  .meta { font-size: 12.5px; color: var(--sub); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
  .check {
    width: 24px; height: 24px; flex: none; border-radius: 50%; border: 2px solid var(--sub);
    display: grid; place-items: center; font-weight: 900; font-size: 13px;
  }
  .check:hover { border-color: var(--ok); }
  .check.on { background: var(--ok); border-color: var(--ok); color: #fff; }
  .body { padding: 4px 14px 14px 52px; display: flex; flex-direction: column; gap: 10px; }
  .subs { display: flex; flex-direction: column; }
  .sub { display: flex; align-items: center; gap: 9px; padding: 4px 0; }
  .sub input { width: 17px; height: 17px; accent-color: var(--ok); flex: none; }
  .sub span { flex: 1; }
  .sub input.name {
    flex: 1; min-width: 0; width: auto; height: auto; padding: 2px 6px; margin-left: -6px; font: inherit; color: inherit;
    background: none; border: 1px solid transparent; border-radius: 7px; text-overflow: ellipsis;
  }
  .sub input.name:hover { border-color: var(--line); }
  .sub input.name:focus { border-color: var(--accent); background: var(--card); outline: none; }
  .sub.on input.name:not(:focus) { color: var(--sub); text-decoration: line-through; }
  .res { flex: none; font-size: 12px; font-weight: 700; padding: 1px 9px; border: 1px solid var(--line); border-radius: 99px; color: var(--sub); }
  .res.has { color: var(--ink); }
  .bilan .yes { flex-direction: row; align-items: center; gap: 6px; }
  .bilan .yes input { width: 16px; height: 16px; flex: none; }
  .bilan { display: grid; grid-template-columns: repeat(5, 1fr); gap: 8px; padding: 6px 0 10px 26px; }
  .bilan label { display: flex; flex-direction: column; gap: 3px; font-size: 11.5px; font-weight: 700; color: var(--sub); }
  .bilan label.wide { grid-column: span 5; }
  .bilan input { width: 100%; }
  .sub input.score { width: 92px; height: auto; flex: none; padding: 2px 6px; font-size: 12.5px; }
  .sub.on span { color: var(--sub); text-decoration: line-through; }
  .x { color: var(--sub); font-size: 18px; padding: 0 6px; visibility: hidden; }
  .sub:hover .x { visibility: visible; }
  .grid { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; }
  .grid label { display: flex; flex-direction: column; gap: 4px; font-size: 12px; font-weight: 700; color: var(--sub); }
  .ptsrow { display: flex; align-items: center; gap: 8px; }
  .ptsrow input { width: 70px; }
  .hint { font-weight: 500; color: var(--sub); }
  .look { display: flex; align-items: center; gap: 9px; padding: 4px 0; border: none; background: none; color: inherit; font: inherit; font-weight: 700; cursor: pointer; }
  .look span:last-child { color: var(--sub); }
  .grid .wide { grid-column: 1 / -1; }
  textarea { resize: vertical; }
  .note { display: flex; flex-direction: column; gap: 4px; }
  .note-head { display: flex; align-items: center; justify-content: space-between; gap: 10px; font-size: 12px; font-weight: 700; color: var(--sub); }
  .btn.small { padding: 1px 8px; font-size: 11.5px; }
  .note-read {
    max-width: 80ch; padding: 7px 10px; cursor: text; text-align: left;
    border: 1px solid var(--line); border-radius: 10px; background: var(--card);
    font-size: 14px; font-weight: 400; color: var(--ink); max-height: 70vh; overflow: auto;
  }
  .note-read:hover { border-color: var(--accent); }
  .sheet { position: fixed; inset: 0; z-index: 40; background: rgba(0, 0, 0, .45); display: grid; place-items: center; padding: 20px; }
  .sheet-bg { position: absolute; inset: 0; background: none; border: none; cursor: default; }
  .sheet-in {
    position: relative; width: min(900px, 94vw); max-height: 86vh; display: flex; flex-direction: column;
    background: var(--card); border: 1px solid var(--line); border-radius: 16px; overflow: hidden;
  }
  .sheet-head { display: flex; align-items: center; justify-content: space-between; gap: 12px; padding: 12px 16px; border-bottom: 1px solid var(--line); background: var(--soft); }
  .sheet-text { padding: 18px 22px; overflow: auto; font-size: 18px; max-width: 80ch; }
  .actions { display: flex; gap: 8px; justify-content: flex-end; }
</style>
