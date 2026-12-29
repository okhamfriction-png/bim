<script>
  // Écrire à la main ce qui se dit et ce qui se colle : les temps du script, le hook, la
  // description, et les champs du type (qui appeler, pourquoi). Pour une tâche — le
  // micro-trottoir du jour, la maxime — ou pour une de ses sous-tâches, une vidéo parmi trois.
  // `only` : une seule carte, celle dont on a touché le crayon (script, hook, description…).
  import Icone from './Icone.svelte';
  import { schemeOf, hasScript, hookOptional, textsFrom, setTexts, FIELD_HINTS } from './store.svelte.js';
  import { typeOf, taskColor, TYPE_FIELDS } from './types.js';

  let { t, s = null, only = '', onclose } = $props();
  const type = typeOf(t);
  const scripted = hasScript(type);
  const x = textsFrom(s ? s.parts : t.meta, type, { note: s?.note, others: !!s });
  const has = (k) => !only || only === k;
  // Ce qu'une conversation a ajouté d'autre sur une vidéo : ça ne se touche que par son crayon.
  const extra = x.extras.find(([k]) => k === only);
  // [clé, libellé, repère, lignes]
  const rows = [
    ...(scripted && has('script') ? schemeOf(type).map(([k, label, icon]) => [k, label, icon, 2]) : []),
    ...(scripted ? [['hook', 'Hook', 'title', 1], ['description', 'Description', 'edit_note', 3]].filter(([k]) => has(k)) : []),
    ...(extra ? [[only, only, 'sticky_note_2', 3]] : []),
    ...(!s && !only ? (TYPE_FIELDS[type] ?? []).map(([k, label]) => [k, label, 'notes', k === 'qui' ? 1 : 2]) : []),
  ];
  const first = (k) =>
    k === 'hook' ? x.hook
    : k === 'description' ? x.description
    : extra && k === only ? extra[1]
    : scripted && schemeOf(type).some(([y]) => y === k) ? (x.script.find((p) => p[0] === k)?.[2] ?? '')
    : String(t.meta?.[k] ?? '').trim();
  let values = $state(Object.fromEntries(rows.map(([k]) => [k, first(k)])));
  // Le hook d'une maxime est facultatif : son champ n'est là que s'il est déjà écrit, ou une
  // fois demandé par « + Hook ».
  let hookShown = $state(!hookOptional(type) || !!x.hook);
  let hookAsked = $state(only === 'hook');
  const focus = (node) => { node.focus(); };

  function save(e) {
    e.preventDefault();
    const out = { ...values };
    if (!hookShown) delete out.hook;
    // Le script écrit d'un bloc ne cède la place à ses temps que si ce sont eux qu'on écrit.
    setTexts(t, s, out, scripted && has('script'));
    onclose?.(true);
  }
</script>

<form class="textes" style="--c: {taskColor(t)}" onsubmit={save}>
  <b class="who"><Icone k="edit" /> {only ? { script: 'Script', hook: 'Hook', description: 'Description' }[only] ?? only : s ? s.title : t.title}</b>
  {#each rows as [k, label, icon, lines]}
    {#if k === 'hook' && !hookShown}
      <button type="button" class="more" onclick={() => { hookShown = true; hookAsked = true; }}>＋ Hook</button>
    {:else if k === 'hook' && hookAsked}
      <label>
        {#if k !== only}<span><Icone k={icon} /> {label}</span>{/if}
        <textarea rows={lines} bind:value={values[k]} placeholder={FIELD_HINTS[k] ?? ''} aria-label={label} use:focus></textarea>
      </label>
    {:else}
      <label>
        <!-- Seul, il porte déjà son nom en titre. -->
        {#if k !== only}<span><Icone k={icon} /> {label}</span>{/if}
        <textarea rows={lines} bind:value={values[k]} placeholder={FIELD_HINTS[k] ?? ''} aria-label={label}></textarea>
      </label>
    {/if}
  {/each}
  <div class="end">
    <button type="button" class="btn" onclick={() => onclose?.(false)}>Annuler</button>
    <button class="btn primary">Enregistrer</button>
  </div>
</form>

<style>
  .textes {
    display: flex; flex-direction: column; gap: 10px; margin: 8px 0 10px; padding: 12px 14px 14px;
    border: 1px solid color-mix(in srgb, var(--c) 45%, var(--line)); border-radius: 14px;
    background: color-mix(in srgb, var(--c) 5%, var(--card));
  }
  .who { font-size: 14px; }
  label { display: flex; flex-direction: column; gap: 4px; }
  label span { font-size: 11px; font-weight: 900; letter-spacing: .6px; text-transform: uppercase; color: var(--sub); }
  textarea { width: 100%; resize: vertical; field-sizing: content; min-height: 2.4em; line-height: 1.45; }
  .more {
    align-self: flex-start; padding: 6px 13px; border: 0; border-radius: 99px; cursor: pointer;
    font: inherit; font-size: 13px; font-weight: 800; color: var(--ink);
    background: color-mix(in srgb, var(--c) 14%, transparent);
  }
  .more:hover { background: color-mix(in srgb, var(--c) 24%, transparent); }
  .end { display: flex; justify-content: flex-end; gap: 8px; margin-top: 2px; }
</style>
