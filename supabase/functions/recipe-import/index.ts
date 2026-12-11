import {createRecipeImportHandler} from './handler.mjs';
import {defaultRecipeHosts} from './recipe_document.mjs';

const hosts = (Deno.env.get('RECIPE_IMPORT_HOSTS') ?? defaultRecipeHosts.join(','))
  .split(',').map(s => s.trim().toLowerCase()).filter(Boolean);
Deno.serve(createRecipeImportHandler({hosts}));
