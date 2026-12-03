<script>
  // Lecture d'un descriptif : retours à la ligne gardés, interligne aéré, lignes « - » en liste.
  // Le texte enregistré ne change jamais : c'est seulement l'affichage.
  let { text = '' } = $props();
  /** Découpe en blocs : suites de lignes « - » en liste, le reste en paragraphes. */
  function blocks(s) {
    const out = [];
    for (const line of (s ?? '').split('\n')) {
      const item = /^\s*[-–•]\s+(.*)$/.exec(line);
      const last = out[out.length - 1];
      if (item) {
        if (last?.list) last.items.push(item[1]);
        else out.push({ list: true, items: [item[1]] });
      } else if (last && !last.list) last.text += '\n' + line;
      else out.push({ list: false, text: line });
    }
    return out;
  }
  const parts = $derived(blocks(text));
</script>

{#each parts as part}
  {#if part.list}
    <ul>{#each part.items as item}<li>{item}</li>{/each}</ul>
  {:else}
    <p>{part.text}</p>
  {/if}
{/each}

<style>
  p { white-space: pre-wrap; line-height: 1.5; margin: 0 0 .6em; }
  p:last-child { margin-bottom: 0; }
  ul { margin: 0 0 .6em; padding-left: 1.3em; line-height: 1.5; }
  ul:last-child { margin-bottom: 0; }
  li { margin: .15em 0; }
</style>
