<script>
  import Icone from './Icone.svelte';
  import {
    vault, exists, allNotes, noteCats, NOTE_ICON, NOTE_COLOR, NOTE_WHAT, createVault, unlock, lock,
    saveNote, removeNote,
    newNote, newItem, syncNotes,
  } from './notes.svelte.js';
  import { app } from './store.svelte.js';
  import { courses, courseItems, addCourse, toggleCourse, clearCourses, syncCourses } from './courses.svelte.js';

  let { liaison } = $props();
  let code = $state('');
  let again = $state('');
  let error = $state('');
  let cat = $state('');
  let query = $state('');
  let editing = $state(null); // copie de la note en cours de modification
  let fresh = $state(false);
  let otherCat = $state('');
  let line = $state('');
  let shown = $state({}); // id → valeur cachée affichée
  let copied = $state('');
  let quick = $state({}); // id → texte en cours d'ajout à la liste
  let article = $state('');
  let fast = $state(''); // note tapée en une ligne
  let more = $state(false); // options repliées de la fiche

  // Les listes rangées dans la catégorie « Courses » du coffre rejoignent la liste commune.
  $effect(() => {
    if (!vault.unlocked) return;
    for (const n of allNotes().filter((n) => n.cat === 'Courses' && n.items.length)) {
      for (const i of n.items) if (!i.done) addCourse(i.text);
      if (!n.body && !n.secret) removeNote(n);
      else saveNote({ ...$state.snapshot(n), items: [], cat: 'Mémos' });
    }
  });
  function capture(e) {
    e.preventDefault();
    if (!fast.trim()) return;
    saveNote({ ...newNote(cat || 'Mémos'), title: fast.trim() });
    fast = '';
  }

  // On cherche dans tout le coffre, dossier ouvert ou non ; sans recherche, on ne voit que
  // le dossier ouvert, et à la racine les notes épinglées.
  const pinned = $derived(allNotes().filter((n) => n.pinned));
  const list = $derived(
    allNotes().filter((n) => {
      const q = query.toLowerCase().trim();
      if (q)
        return (
          n.title.toLowerCase().includes(q) || n.body.toLowerCase().includes(q) ||
          n.items.some((i) => i.text.toLowerCase().includes(q))
        );
      return cat ? n.cat === cat : n.pinned;
    }),
  );

  async function go(e) {
    e.preventDefault();
    if (vault.busy) return;
    if (!exists() && code !== again) {
      error = 'Les deux codes ne sont pas identiques.';
      return;
    }
    error = (await (exists() ? unlock(code) : createVault(code))) ?? '';
    if (!error) code = again = '';
  }
  function copy(text, id) {
    navigator.clipboard?.writeText(text);
    copied = id;
    setTimeout(() => (copied = ''), 1200);
  }
  function edit(n) {
    editing = n ? JSON.parse(JSON.stringify($state.snapshot(n))) : newNote(cat || 'Mémos');
    fresh = !n;
    otherCat = '';
    line = '';
    more = editing.items.length > 0 || editing.pinned || !noteCats().includes(editing.cat);
  }
  function addLine() {
    if (!line.trim()) return;
    editing.items.push(newItem(line.trim()));
    line = '';
  }
  function save() {
    addLine();
    const n = editing;
    if (otherCat.trim()) n.cat = otherCat.trim();
    n.title = n.title.trim();
    if (!n.title && !n.body.trim() && !n.secret && !n.items.length) return (editing = null);
    saveNote(n);
    editing = null;
  }
  function del() {
    if (!confirm('Supprimer cette note ? Elle disparaît aussi du téléphone.')) return;
    removeNote(editing);
    editing = null;
  }
  function toggle(n, i) {
    i.done = !i.done;
    saveNote(n);
  }
  function quickAdd(n) {
    const s = (quick[n.id] ?? '').trim();
    if (!s) return;
    n.items.push(newItem(s));
    quick[n.id] = '';
    saveNote(n);
  }
  function clearDone(n) {
    n.items = n.items.filter((i) => !i.done);
    saveNote(n);
  }
</script>

<article class="courses">
  <div class="title"><span><Icone k="shopping_cart" /></span><b>Courses</b><small>{courseItems().filter((i) => !i.done).length || 'Rien'} à acheter</small></div>
  {#if courses.error}<p class="err pad">{courses.error} <button class="link" onclick={syncCourses}>Réessayer</button></p>{/if}
  {#each courseItems() as i (i.id)}
    <label class="item" class:done={i.done}>
      <input type="checkbox" checked={i.done} onchange={() => toggleCourse(i)} /><span>{i.text}</span>
    </label>
  {/each}
  <form class="row" onsubmit={(e) => { e.preventDefault(); addCourse(article); article = ''; }}>
    <input class="quick" bind:value={article} placeholder="+ Ajouter un article" />
    {#if courseItems().some((i) => i.done)}
      <button type="button" class="mini" onclick={clearCourses}>Retirer les cochés</button>
    {/if}
  </form>
</article>

{#if !vault.unlocked && !exists() && !(app.repo && app.token)}
  <!-- Pas relié : le coffre existe peut-être ailleurs, on n'en crée pas un second. -->
  <div class="gate">
    <div class="big"><Icone k="link" /></div>
    <h3>Relie d'abord cet ordinateur</h3>
    <p class="muted">
      Ton coffre de notes est rangé dans ton dépôt GitHub. Relie Bim ici, puis ouvre le coffre avec
      ton code habituel. Sur ton téléphone : Réglages → Relier un autre appareil.
    </p>
    <button class="btn primary" onclick={liaison}>Relier avec un code de liaison</button>
  </div>
{:else if !vault.unlocked}
  <form class="gate" onsubmit={go}>
    <div class="big"><Icone k="lock" /></div>
    <h3>{exists() ? 'Tes notes sont sous clé' : 'Crée ton coffre de notes'}</h3>
    <p class="muted">
      {exists()
        ? "Entre ton code pour les voir. Il n'est demandé qu'une fois par appareil."
        : 'Codes de bâtiment, adresses, mots de passe, jetons : tout est chiffré ici avec un code que toi seul connais, puis synchronisé avec le téléphone.'}
    </p>
    <input type="password" bind:value={code} placeholder="Code du coffre" autocomplete="off" />
    {#if !exists()}
      <input type="password" bind:value={again} placeholder="Le même code, une seconde fois" autocomplete="off" />
    {/if}
    {#if error}<p class="err">{error}</p>{/if}
    <button class="btn primary" disabled={vault.busy}>{vault.busy ? 'Un instant…' : exists() ? 'Ouvrir' : 'Créer le coffre'}</button>
    {#if !exists()}
      <p class="muted small">Retiens bien ce code : il n'est écrit nulle part. Si tu l'oublies, personne ne peut rouvrir le coffre.</p>
    {/if}
  </form>
{:else}
  <!-- La barre du haut : le dossier ouvert avec sa flèche de retour, ou le coffre. -->
  <div class="head">
    {#if cat}
      <button class="back" onclick={() => (cat = '')} aria-label="Tous les dossiers">←</button>
    {/if}
    <span class="ico"><Icone k={cat ? (NOTE_ICON[cat] ?? 'label') : 'folder'} /></span>
    <b>{cat || 'Mes notes'}</b>
    <span class="grow"></span>
    <button class="btn" onclick={() => edit(null)} title="Note détaillée">+ Détaillée</button>
    <button class="btn" onclick={lock} title="Fermer le coffre sur cet ordinateur"><Icone k="lock_open" /></button>
  </div>
  {#if allNotes().length > 5}
    <div class="bar search"><input bind:value={query} placeholder="Chercher dans tout le coffre" /></div>
  {/if}
  <form class="bar" onsubmit={capture}>
    <input bind:value={fast} placeholder={cat ? `Écrire dans « ${cat} », puis Entrée` : 'Écrire une note, puis Entrée'} />
  </form>
  {#if vault.sync === 'error'}<p class="err pad">{vault.error} <button class="link" onclick={syncNotes}>Réessayer</button></p>{/if}
  <div class="scroll">
    <!-- La grille des dossiers, quand on n'en a ouvert aucun et qu'on ne cherche pas. -->
    {#if !cat && !query.trim()}
      <div class="folders">
        {#each noteCats() as c}
          {@const n = allNotes().filter((x) => x.cat === c).length}
          <button class="folder" class:full={n > 0} style="--c: {NOTE_COLOR[c] ?? '#667085'}" onclick={() => (cat = c)}>
            <span class="line1"><span class="pill"><Icone k={NOTE_ICON[c] ?? 'label'} /></span><span class="n">{n}</span></span>
            <b>{c}</b>
            {#if NOTE_WHAT[c]}<small>{NOTE_WHAT[c]}</small>{/if}
          </button>
        {/each}
      </div>
      {#if pinned.length}<h4 class="sect"><Icone k="push_pin" /> Épinglées</h4>{/if}
      {#if !allNotes().length}
        <p class="muted empty">Le coffre est vide. Écris une ligne au-dessus, ou ouvre un dossier pour y ranger ta première note.</p>
      {/if}
    {/if}
    {#if (cat || query.trim()) && !list.length}
      <p class="muted empty">{query.trim() ? 'Rien ne correspond.' : 'Ce dossier est vide.'}</p>
    {/if}
    {#each list as n (n.id)}
      <article>
        <button class="title" onclick={() => edit(n)} title="Modifier">
          <span style="color: {NOTE_COLOR[n.cat] ?? '#667085'}"><Icone k={NOTE_ICON[n.cat] ?? 'label'} /></span>
          <b>{n.title || 'Sans titre'}</b>
          <small>{n.cat}{n.items.length ? ` · ${n.items.filter((i) => i.done).length}/${n.items.length}` : ''}{#if n.pinned} · <Icone k="push_pin" />{/if}</small>
        </button>
        {#if n.body}
          <div class="row">
            <pre>{n.body}</pre>
            <button class="mini" onclick={() => copy(n.body, n.id + 'b')}>{copied === n.id + 'b' ? 'Copié' : 'Copier'}</button>
          </div>
        {/if}
        {#if n.secret}
          <div class="row">
            <code>{shown[n.id] ? n.secret : '••••••••••'}</code>
            <button class="mini" onclick={() => (shown[n.id] = !shown[n.id])}>{shown[n.id] ? 'Cacher' : 'Montrer'}</button>
            <button class="mini" onclick={() => copy(n.secret, n.id + 's')}>{copied === n.id + 's' ? 'Copié' : 'Copier'}</button>
          </div>
        {/if}
        {#if n.items.length}
          {#each [...n.items.filter((i) => !i.done), ...n.items.filter((i) => i.done)] as i (i.id)}
            <label class="item" class:done={i.done}>
              <input type="checkbox" checked={i.done} onchange={() => toggle(n, i)} /><span>{i.text}</span>
            </label>
          {/each}
          <form class="row" onsubmit={(e) => { e.preventDefault(); quickAdd(n); }}>
            <input class="quick" bind:value={quick[n.id]} placeholder="+ Ajouter à la liste" />
            {#if n.items.some((i) => i.done)}
              <button type="button" class="mini" onclick={() => clearDone(n)}>Retirer les cochés</button>
            {/if}
          </form>
        {/if}
      </article>
    {/each}
  </div>
{/if}

{#if editing}
  <div class="veil" onclick={() => (editing = null)} role="presentation"></div>
  <div class="panel" role="dialog" aria-label="Note">
    <input class="h" bind:value={editing.title} placeholder="Titre" />
    <textarea rows="4" bind:value={editing.body} placeholder="Le texte de la note (adresse, code de bâtiment…)"></textarea>
    <div class="cats wrap top">
      {#each noteCats() as c}
        <button class:on={editing.cat === c && !otherCat.trim()} onclick={() => { editing.cat = c; otherCat = ''; }}><Icone k={NOTE_ICON[c] ?? 'label'} /> {c}</button>
      {/each}
    </div>
    {#if ['Mots de passe', 'Jetons'].includes(editing.cat) || editing.secret}
      <input type="password" bind:value={editing.secret} autocomplete="new-password"
        placeholder={editing.cat === 'Jetons' ? 'Le jeton (masqué dans la liste)' : 'Le mot de passe (masqué dans la liste)'} />
    {/if}
    {#if !more}
      <button class="link left" onclick={() => (more = true)}>Plus d'options</button>
    {:else}
      <h4>Cases à cocher</h4>
      {#each editing.items as i (i.id)}
        <div class="row">
          <input type="checkbox" class="box" bind:checked={i.done} />
          <input bind:value={i.text} />
          <button class="mini" onclick={() => (editing.items = editing.items.filter((x) => x !== i))}>✕</button>
        </div>
      {/each}
      <form onsubmit={(e) => { e.preventDefault(); addLine(); }}>
        <input bind:value={line} placeholder="Ajouter une ligne (Entrée pour enchaîner)" />
      </form>
      <input bind:value={otherCat} placeholder="Ranger dans une nouvelle catégorie" />
      <label class="item pin"><input type="checkbox" bind:checked={editing.pinned} /><span>Épingler en haut</span></label>
    {/if}
    <div class="actions">
      {#if !fresh}<button class="btn" onclick={del}>Supprimer</button>{/if}
      <span class="grow"></span>
      <button class="btn" onclick={() => (editing = null)}>Annuler</button>
      <button class="btn primary" onclick={save}>{fresh ? 'Ajouter' : 'Enregistrer'}</button>
    </div>
  </div>
{/if}

<style>
  .courses { margin: 10px 12px 0; }
  .search { border-top: 0; padding-top: 0; }
  .top { padding-top: 6px; }
  .left { align-self: flex-start; color: var(--sub); padding: 6px 0; }
  .gate { display: flex; flex-direction: column; gap: 10px; padding: 26px 22px; align-items: stretch; text-align: center; overflow: auto; }
  .big { font-size: 34px; }
  h3 { margin: 0; font-size: 18px; }
  h4 { margin: 14px 0 4px; font-size: 12px; letter-spacing: .5px; text-transform: uppercase; color: var(--sub); }
  p { margin: 0; }
  .small { font-size: 12.5px; }
  .err { color: var(--p0); font-weight: 600; }
  .pad { padding: 0 14px 8px; }
  .link { color: inherit; text-decoration: underline; font-weight: 700; }
  .bar { display: flex; gap: 8px; padding: 10px 12px; border-top: 1px solid var(--line); }
  .bar .btn { flex: none; white-space: nowrap; }
  .head { display: flex; align-items: center; gap: 9px; padding: 12px 12px 6px; }
  .head b { font-size: 19px; }
  .head .ico { font-size: 18px; }
  .head .btn { flex: none; white-space: nowrap; }
  .back { border: 1px solid var(--line); border-radius: 9px; width: 28px; height: 28px; font-size: 15px; flex: none; }
  .sect { margin: 4px 2px 0; font-size: 12px; letter-spacing: .5px; text-transform: uppercase; color: var(--sub); }
  .folders { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 10px; }
  .folder { display: flex; flex-direction: column; align-items: flex-start; gap: 2px; text-align: left;
            border: 1px solid var(--line); border-radius: 14px; padding: 11px 12px; background: var(--card); }
  .folder.full { border-color: color-mix(in srgb, var(--c) 55%, transparent); }
  .folder:hover { border-color: var(--c); }
  .folder .line1 { display: flex; align-items: center; width: 100%; margin-bottom: 5px; }
  .folder .pill { width: 32px; height: 32px; border-radius: 10px; display: inline-flex; align-items: center;
                  justify-content: center; font-size: 16px; background: color-mix(in srgb, var(--c) 16%, transparent); }
  .folder .n { margin-left: auto; font-size: 17px; font-weight: 900; }
  .folder b { font-size: 14.5px; }
  .folder small { color: var(--sub); font-size: 11.5px; line-height: 1.25; }
  .cats { display: flex; gap: 6px; padding: 0 12px 10px; overflow-x: auto; }
  .cats.wrap { flex-wrap: wrap; padding: 0 0 8px; }
  .cats button {
    border: 1.5px solid var(--line); border-radius: 99px; padding: 5px 11px; font-size: 13px; font-weight: 600; white-space: nowrap;
  }
  .cats button.on { border-color: var(--accent); background: color-mix(in srgb, var(--accent) 20%, transparent); font-weight: 800; }
  .scroll { overflow: auto; flex: 1; min-height: 0; padding: 0 12px 96px; display: flex; flex-direction: column; gap: 10px; }
  .empty { padding: 30px; text-align: center; }
  article { border: 1px solid var(--line); border-radius: 12px; overflow: hidden; flex: none; }
  .title { display: flex; align-items: baseline; gap: 8px; width: 100%; text-align: left; padding: 9px 12px; background: var(--soft); }
  .title b { font-size: 15px; }
  .title small { color: var(--sub); margin-left: auto; white-space: nowrap; }
  .row { display: flex; align-items: center; gap: 8px; padding: 6px 12px; }
  pre { margin: 0; flex: 1; white-space: pre-wrap; word-break: break-word; font: inherit; user-select: text; }
  code { flex: 1; font-size: 14px; word-break: break-all; }
  .mini { font-size: 12.5px; font-weight: 700; color: var(--sub); border: 1px solid var(--line); border-radius: 8px; padding: 3px 8px; flex: none; }
  .mini:hover { color: var(--ink); border-color: var(--sub); }
  .item { display: flex; gap: 9px; align-items: center; padding: 5px 12px; cursor: pointer; }
  .item input, .box { width: 17px; height: 17px; accent-color: var(--ok); flex: none; }
  .item.done span { color: var(--sub); text-decoration: line-through; }
  .quick { border: 0; padding: 4px 0; background: none; }
  .pin { padding: 12px 0 0; }
  .veil { position: fixed; inset: 0; background: rgba(0, 0, 0, .35); z-index: 10; }
  .panel {
    position: fixed; top: 0; right: 0; bottom: 0; width: min(440px, 100vw); z-index: 11;
    background: var(--card); border-left: 1px solid var(--line); padding: 20px; overflow: auto;
    display: flex; flex-direction: column; gap: 6px;
  }
  .panel .row { padding: 2px 0; }
  .h { font-size: 18px; font-weight: 800; }
  .actions { display: flex; gap: 8px; margin-top: 18px; }
  .grow { flex: 1; }
</style>
