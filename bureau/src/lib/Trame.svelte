<script>
  // La trame d'une face cam : ce qui est écrit, ce qui manque, et ses cases à remplir. Changer de case garde ce qui est
  // écrit. Comme TrameLue et TrameEcrite sur le téléphone (lib/trame.dart).
  import { onDestroy, tick, untrack } from 'svelte';
  import Icone from './Icone.svelte';
  import { CASES, trameDe, resteTrame, poserTrame } from './trame.js';
  let { t, i, ecrire = $bindable(false) } = $props();
  const ecrit = $derived(trameDe(i));
  const reste = $derived(resteTrame(i));
  let valeurs = $state({});
  let form = $state();
  const puces = (x) => [...(x ? x.split('\n') : []), ''];
  // Chaque ouverture repart de ce qui est enregistré.
  $effect.pre(() => {
    if (ecrire) untrack(() => {
      valeurs = Object.fromEntries(CASES.map(([k, , , , , o]) => [k, o.puces ? puces(ecrit[k]) : ecrit[k] ?? '']));
      tick().then(() => form?.querySelector('textarea')?.focus());
    });
  });
  function garder() {
    const neuf = trameDe({ trame: Object.fromEntries(Object.entries(valeurs).map(([k, x]) => [k, Array.isArray(x) ? x.join('\n') : x])) });
    if (JSON.stringify(neuf) !== JSON.stringify(ecrit)) poserTrame(t, i.texte, neuf);
  }
  // Fermer la fenêtre (Échap compris) garde aussi ce qui est écrit.
  onDestroy(() => ecrire && garder());
  /** Toujours un point de libre à la fin. */
  function suite(k) {
    if (valeurs[k].at(-1).trim()) valeurs[k].push('');
  }
  /** Entrée va au point d'après ; retour arrière sur un point vide revient au précédent. */
  function touche(e, k, n) {
    const a = (m) => form.querySelector(`[data-p="${k}${m}"]`)?.focus();
    if (e.key === 'Enter' && !e.isComposing) { e.preventDefault(); a(n + 1); }
    else if (e.key === 'Backspace' && !valeurs[k][n] && n > 0) {
      e.preventDefault();
      if (n < valeurs[k].length - 1) valeurs[k].splice(n, 1);
      a(n - 1);
    }
  }
</script>

{#snippet titre([, nom, , icone, couleur])}<b class="t"><Icone k={icone} c={couleur} /> {nom}</b>{/snippet}

{#if ecrire}
  <form bind:this={form} onsubmit={(e) => { e.preventDefault(); garder(); ecrire = false; }} onfocusout={garder}>
    {#each CASES as c (c[0])}
      {@const [k, nom, aide, , couleur, o] = c}
      <div class="case">
        {@render titre(c)}
        {#if o.puces}
          {#each valeurs[k] ?? [] as _, n}
            <div class="p"><i style="background: {couleur}"></i>
              <textarea rows="1" data-p="{k}{n}" bind:value={valeurs[k][n]} placeholder={aide} aria-label="{nom}, point {n + 1}"
                oninput={() => suite(k)} onkeydown={(e) => touche(e, k, n)}></textarea></div>
          {/each}
        {:else}
          <textarea rows="1" bind:value={valeurs[k]} placeholder={aide} aria-label={nom}></textarea>
        {/if}
      </div>
    {/each}
    <button class="ok">Enregistrer</button>
  </form>
{:else}
  <div class="lue">
    {#each CASES.filter(([k]) => ecrit[k]) as c (c[0])}
      <div class="case">
        {@render titre(c)}
        {#if c[5].puces}
          <ul style="--c: {c[4]}">{#each ecrit[c[0]].split('\n') as l}<li>{l}</li>{/each}</ul>
        {:else}<p>{ecrit[c[0]]}</p>{/if}
      </div>
    {/each}
    {#if Object.keys(ecrit).length && reste.length}<small>Il manque : {reste.map((c) => c[1].toLowerCase()).join(', ')}</small>{/if}
    {#if i.etat !== 'faite'}
      <button onclick={() => (ecrire = true)}><Icone k="edit" /> {!Object.keys(ecrit).length ? 'Écrire la trame' : reste.length ? 'Continuer la trame' : 'Modifier la trame'}</button>
    {/if}
  </div>
{/if}

<style>
  .lue, form { margin: 6px 0 12px; }
  .case { margin-bottom: 12px; }
  .t { display: flex; align-items: center; gap: 6px; margin-bottom: 4px; font-size: 13px; font-weight: 750; color: var(--sub); }
  p { margin: 0; font-size: 15px; line-height: 1.45; color: var(--ink); white-space: pre-line; overflow-wrap: anywhere; }
  ul { margin: 0; padding-left: 18px; list-style: disc; font-size: 15px; line-height: 1.45; }
  li { margin: 2px 0; overflow-wrap: anywhere; }
  li::marker { color: var(--c); }
  small { display: block; margin-bottom: 10px; font-size: 13px; color: var(--sub); }
  textarea { width: 100%; min-height: 40px; box-sizing: border-box; padding: 9px 11px; border: 1px solid var(--line); border-radius: 11px;
             background: var(--card); color: var(--ink); font: inherit; font-size: 15px; line-height: 1.4; resize: none; field-sizing: content; }
  textarea:focus { outline: none; border-color: var(--ink); }
  .p { display: flex; align-items: center; gap: 9px; margin-bottom: 6px; }
  .p i { flex: none; width: 7px; height: 7px; margin-left: 4px; border-radius: 50%; }
  button { min-height: 40px; padding: 8px 14px; border: 1px solid var(--line); border-radius: 12px; background: var(--soft); color: var(--ink);
           font: inherit; font-size: 13.5px; font-weight: 650; cursor: pointer; }
  .ok { width: 100%; background: var(--ink); color: var(--card); }
</style>
