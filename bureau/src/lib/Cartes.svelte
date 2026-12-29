<script>
  // Les cartes d'un jeu de textes, toujours dans le même ordre : Script, Hook, Description. Les
  // mêmes pour une vidéo, un micro-trottoir ou une maxime : on reconnaît la forme. Chacune se
  // copie d'un geste, et se récrit sur place par son crayon. Même dessin que sur le téléphone (TextCards, lib/tout.dart).
  import Icone from './Icone.svelte';
  import Textes from './Textes.svelte';
  // `flush` : sans retrait à gauche. `t` (et `s`, une de ses vidéos) : à qui sont ces textes, pour les
  // modifier ; sans elle, on ne fait que lire (l'historique).
  let { x, color, flush = false, t = null, s = null } = $props();
  let writing = $state(''); // la carte en train d'être récrite

  let copied = $state('');
  // « Copié » ne s'affiche que si le texte est vraiment parti dans le presse-papiers : le
  // navigateur peut refuser, et l'ancienne méthode prend alors le relais.
  async function copyBlock(id, text) {
    let ok = false;
    try {
      await navigator.clipboard.writeText(text);
      ok = true;
    } catch {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.cssText = 'position:fixed;top:0;left:0;opacity:0';
      document.body.appendChild(ta);
      ta.select();
      try { ok = document.execCommand('copy'); } catch { ok = false; }
      ta.remove();
    }
    copied = ok ? id : 'raté:' + id;
    setTimeout(() => { if (copied === id || copied === 'raté:' + id) copied = ''; }, ok ? 1600 : 2600);
  }
</script>

{#snippet card(id, icon, label, text, kind, parts = [])}
  {#if writing === id}
    <Textes {t} {s} only={id} onclose={() => (writing = '')} />
  {:else}
  <div class="card">
    <div class="chead">
      <span class="cicon"><Icone k={icon} /></span>
      <b>{label}</b>
      <button class="act" class:ok={copied === id} class:ko={copied === 'raté:' + id} onclick={() => copyBlock(id, text)}
        title={copied === id ? 'Copié' : copied === 'raté:' + id ? 'Copie refusée' : 'Copier'} aria-label="Copier : {label}">
        <Icone k={copied === id ? 'check' : copied === 'raté:' + id ? 'close' : 'copy'} />
      </button>
      {#if t}<button class="act" onclick={() => (writing = id)} title="Modifier" aria-label="Modifier : {label}"><Icone k="edit" /></button>{/if}
    </div>
    {#if kind === 'script'}
      {#each parts as [k, name, body, mark]}
        <div class="part {k}">
          <span class="pname"><Icone k={mark} /> {name}</span>
          {#each body.split('\n').filter((l) => l.trim()) as line}<p>{line.trim()}</p>{/each}
        </div>
      {/each}
    {:else}
      <div class="ctext" class:hook={kind === 'hook'}>{text}</div>
    {/if}
  </div>
  {/if}
{/snippet}

<div class="cards" class:flush style="--c: {color}">
  {#if x.script.length}{@render card('script', 'mic', 'Script', x.scriptText, 'script', x.script)}{/if}
  {#if x.hook}{@render card('hook', 'title', 'Hook', x.hook, 'hook')}{/if}
  {#if x.description}{@render card('description', 'edit_note', 'Description', x.description, 'text')}{/if}
  {#each x.extras as [label, text]}{@render card(label, 'sticky_note_2', label, text, 'text')}{/each}
</div>

<style>
  .cards { display: flex; flex-direction: column; gap: 8px; margin: 6px 0 12px 30px; max-width: 720px; }
  .cards.flush { margin-left: 0; margin-top: 2px; }
  .card { background: var(--card); border: 1px solid var(--line); border-radius: 16px; overflow: hidden; flex: none;
          padding: 10px 10px 13px 12px; box-shadow: 0 2px 8px rgba(0, 0, 0, .04); }
  .chead { display: flex; align-items: center; gap: 8px; margin-bottom: 10px; }
  .chead b { flex: 1; font-size: 15px; font-weight: 800; }
  .cicon { width: 28px; height: 28px; border-radius: 9px; display: grid; place-items: center; font-size: 15px; color: var(--c);
           background: color-mix(in srgb, var(--c) 14%, transparent); }
  .act { flex: none; display: grid; place-items: center; width: 34px; height: 34px; padding: 0; border: none; border-radius: 50%;
         font-size: 16px; line-height: 1; color: var(--c); background: color-mix(in srgb, var(--c) 13%, transparent); cursor: pointer; }
  .act:hover { background: color-mix(in srgb, var(--c) 24%, transparent); }
  .act.ok { background: var(--ok); color: #fff; }
  .act.ko { background: var(--p0); color: #fff; }
  .ctext { white-space: pre-wrap; font-size: 15px; line-height: 1.45; color: var(--ink); user-select: text; }
  .ctext.hook { font-size: 17px; font-weight: 800; line-height: 1.3; }
  /* La couleur d'un temps : ambre pour ce qui ouvre, bleu pour le milieu, vert pour la fin. */
  .part { --pc: #3b82f6; border-left: 3px solid color-mix(in srgb, var(--pc) 70%, transparent);
          padding-left: 11px; margin-top: 14px; user-select: text; }
  .part:first-of-type { margin-top: 0; }
  .part.accroche, .part.question { --pc: #f59e0b; }
  .part.chute, .part.conclusion { --pc: #10b981; }
  .pname { font-size: 13px; font-weight: 900; color: var(--pc); }
  .part p { margin: 5px 0 0; font-size: 15.5px; line-height: 1.42; color: var(--ink); }
</style>
