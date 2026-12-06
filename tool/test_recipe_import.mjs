import {strict as assert} from 'node:assert';
import {extractRecipeDocument,validateRecipeUrl} from '../supabase/functions/recipe-import/recipe_document.mjs';
import {createRecipeImportHandler} from '../supabase/functions/recipe-import/handler.mjs';
const html = value => `<html><script type="application/ld+json">invalid</script><script type='application/ld+json'>${JSON.stringify(value)}</script></html>`;
const recipe = {'@type':'Recipe', name:'Pasta &amp; Gemüse', recipeYield:'4 Portionen', totalTime:'PT1H5M',
  recipeIngredient:['300 g Nudeln','1 Stück Zucchini'],
  recipeInstructions:[{'@type':'HowToSection',itemListElement:[{'@type':'HowToStep',text:'<b>Nudeln</b> kochen.'},{'@type':'HowToStep',text:'Gemüse braten.'}]}]};
const text = extractRecipeDocument(html({'@graph':[{'@type':'WebPage'}, recipe]}));
assert.match(text,/Pasta & Gemüse\nPortionen: 4\nZeit: 65/);
assert.match(text,/Zutaten:\n300 g Nudeln\n1 Stück Zucchini\nZubereitung:\nNudeln kochen.\nGemüse braten./);
assert.throws(() => extractRecipeDocument(html({'@type':'Article'})),/kein strukturiertes Rezept/);
assert.throws(() => extractRecipeDocument('x'.repeat(2_000_001)),/groß/);
assert.throws(() => extractRecipeDocument(html({...recipe,recipeInstructions:[]})),/Zubereitung/);
assert.equal(validateRecipeUrl('https://www.chefkoch.de/rezepte/test#section').hash,'');
for (const url of ['http://www.chefkoch.de/a','https://127.0.0.1/x','https://localhost/x','file:///etc/passwd','https://www.chefkoch.de.attacker.com/x','https://user:pass@www.chefkoch.de/x','https://www.chefkoch.de:8443/x','https://169.254.169.254/']) {
  assert.throws(() => validateRecipeUrl(url));
}
const request = url => new Request('https://app.example/functions/v1/recipe-import',{method:'POST',body:JSON.stringify({url})});
let calls = 0;
const handler = createRecipeImportHandler({fetchPage:async () => { calls++; return new Response(html(recipe),{headers:{'content-type':'text/html'}}); }});
const response = await handler(request('https://www.chefkoch.de/rezepte/test'));
assert.equal(response.status,200);
assert.match((await response.json()).text,/Pasta & Gemüse/);
const denied = await handler(request('https://localhost/secrets'));
assert.equal(denied.status,422); assert.equal(calls,1);
const redirected = createRecipeImportHandler({fetchPage:async () => new Response('',{status:302,headers:{location:'https://127.0.0.1/secrets'}})});
assert.equal((await redirected(request('https://www.chefkoch.de/redirect'))).status,422);
const large = createRecipeImportHandler({fetchPage:async () => new Response('x'.repeat(2_000_001),{headers:{'content-type':'text/html'}})});
assert.equal((await large(request('https://www.chefkoch.de/large'))).status,422);
for (let i=0;i<8;i++) await handler(request('https://www.chefkoch.de/rezepte/test'));
assert.equal((await handler(request('https://www.chefkoch.de/rezepte/test'))).status,429);
console.log('PASS: recipe JSON-LD, handler, redirects, request limits, publisher validation and rate limit.');
