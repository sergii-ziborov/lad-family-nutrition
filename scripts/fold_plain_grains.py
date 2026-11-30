"""Buckwheat and lentils are a component, not a dish. Lentils move into the
turkey meatballs they were served with; the steamed chicken patties already
carry vegetables and get no buckwheat, since the course adds no new buckwheat
dishes. Both plain-grain recipes leave the course.
Run once on Lad/public-recipes.json and the en/uk string tables."""
import json, re, sys

RECIPES = 'Lad/public-recipes.json'
DROP = ['photo6_plain_buckwheat', 'photo6_plain_lentils']

PATTIES = 'lunch-steamed-chicken-patties-veg'
MEATBALLS = 'lunch-turkey-meatballs-tomato'

EDITS = {
    MEATBALLS: dict(
        title=('Тефтели из индейки в томатном соусе с чечевицей', 'Turkey meatballs in tomato sauce with lentils', 'Тефтелі з індички в томатному соусі із сочевицею'),
        ingredient=dict(name='Чечевица', amount=60, unit='г', category='Бакалея'), preparation='boiledDrained',
        steps={1: ('Промойте чечевицу, переложите в маленькую кастрюлю, залейте холодной водой и доведите до кипения, затем варите под крышкой на слабом огне 25 минут, пока зёрна не станут мягкими, но сохранят форму. Тем временем остальной лук мелко нарежьте, морковь натрите на крупной тёрке. Сложите их в сотейник, влейте немного воды и тушите под крышкой на среднем огне 5 минут до мягкости. Добавьте нарезанные кубиками томаты и томатную пасту, перемешайте и доведите до кипения.',
                   'Rinse the lentils, put them in a small pan, cover with cold water and bring to a boil, then cook covered over low heat for 25 minutes, until soft but still holding their shape. Meanwhile, finely chop the rest of the onion and coarsely grate the carrot. Put them in a saucepan with a splash of water, cover and cook over medium heat for 5 minutes until soft. Add the diced tomatoes and the tomato paste, stir and bring to a boil.',
                   'Промийте сочевицю, перекладіть у маленьку каструлю, залийте холодною водою й доведіть до кипіння, потім варіть під кришкою на слабкому вогні 25 хвилин, доки зерна не стануть м’якими, але збережуть форму. Тим часом решту цибулі дрібно наріжте, моркву натріть на великій тертці. Складіть їх у сотейник, влийте трохи води й тушкуйте під кришкою на середньому вогні 5 хвилин до м’якості. Додайте нарізані кубиками томати й томатну пасту, перемішайте й доведіть до кипіння.'),
               2: ('Опустите тефтели в кипящий соус, накройте крышкой и тушите на слабом огне 20 минут. Внутри тефтели должны прогреться до 74 °C и стать светлыми, без розового. Слейте с чечевицы лишнюю воду и разложите её по тарелкам, сверху выложите тефтели с соусом. Сбрызните оливковым маслом и посыпьте мелко нарезанной зеленью.',
                   'Drop the meatballs into the bubbling sauce, cover and simmer over low heat for 20 minutes. Inside they should reach 74 °C and be pale with no pink. Drain any water left in the lentils, divide them between the plates and spoon the meatballs and sauce on top. Drizzle with the olive oil and sprinkle with the finely chopped herbs.',
                   'Опустіть тефтелі в киплячий соус, накрийте кришкою й тушкуйте на слабкому вогні 20 хвилин. Усередині тефтелі мають прогрітися до 74 °C і стати світлими, без рожевого. Злийте із сочевиці зайву воду й розкладіть її по тарілках, зверху викладіть тефтелі із соусом. Збризніть оливковою олією й посипте дрібно нарізаною зеленню.')}),
}

data = json.load(open(RECIPES))
recipes = {r['id']: r for r in data['recipes']}
translations = {'en': {}, 'uk': {}}
for rid, edit in EDITS.items():
    r = recipes[rid]
    translations['en'][edit['title'][0]] = edit['title'][1]; translations['uk'][edit['title'][0]] = edit['title'][2]
    r['title'] = edit['title'][0]
    if not any(i['name'] == edit['ingredient']['name'] for i in r['ingredients']):
        r['ingredients'].append(edit['ingredient'])
    r.setdefault('nutrientPreparations', {})[edit['ingredient']['name']] = edit['preparation']
    names = [i['name'] for i in r['ingredients']]
    if 'sourceIngredients' in r and edit['ingredient']['name'] not in r['sourceIngredients']:
        r['sourceIngredients'].append(edit['ingredient']['name'])
    for index, (ru, en, uk) in edit['steps'].items():
        r['steps'][index] = ru
        translations['en'][ru] = en; translations['uk'][ru] = uk
    r['caption'] = r['caption'] if edit['ingredient']['name'] in r['caption'] else r['caption']

data['recipes'] = [r for r in data['recipes'] if r['id'] not in DROP]
for program in data['programs']:
    for key in ('recipeIDs', 'breakfastRecipeIDs'):
        if key in program: program[key] = [x for x in program[key] if x not in DROP]
    for pair in program.get('suggestedPairs', []):
        for key in ('lunchExtraRecipeIDs', 'dinnerExtraRecipeIDs'):
            if key in pair: pair[key] = [x for x in pair[key] if x not in DROP]
    if 'totalRecipeCount' in program: program['totalRecipeCount'] = len(program['recipeIDs'])

text = json.dumps(data, ensure_ascii=False, indent=2) + '\n'
open(RECIPES, 'w').write(text)
for lang, table in translations.items():
    path = f'Lad/{lang}.lproj/Localizable.strings'
    s = open(path).read().rstrip('\n') + '\n\n/* Buckwheat and lentils folded into their mains, 30 November 2026 */\n'
    for key, value in table.items():
        s += '"%s" = "%s";\n' % (key.replace('"', '\\"'), value.replace('"', '\\"'))
    open(path, 'w').write(s)
print('course', len(data['programs'][0]['recipeIDs']), 'recipes', len(data['recipes']))
