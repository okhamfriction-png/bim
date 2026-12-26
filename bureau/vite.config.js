import { defineConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';

// Chemins relatifs : la page marche aussi bien en local que sous /bim/bureau/.
export default defineConfig({
  base: './',
  plugins: [svelte()],
  // Les écritures externes de l’éditeur ne déclenchent pas toujours FSEvents.
  server: { watch: { usePolling: true, interval: 500 } },
});
