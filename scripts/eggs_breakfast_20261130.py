"""Fried eggs become a real breakfast and a green shakshuka joins the breakfasts.

"Яичница на сухой сковороде" was a plain lunch side. It is now a breakfast of
its own, eggs cooked inside sweet pepper rings on a dry non-stick pan, so it
keeps the no-oil idea. The tomato shakshuka stays a lunch (a dish belongs to one
meal); breakfast gets its own green shakshuka with spinach and feta."""
import json

RECIPES = 'Lad/public-recipes.json'
EGGS = 'photo6_dry_pan_eggs'
SHAKSHUKA = 'photo2_shakshuka'

TEXT = [
    ('Глазунья в кольцах перца', 'Eggs fried in pepper rings', 'Глазунья в кільцях перцю'),
    ('Яйцо · Сладкий перец · Зелень', 'Egg · Sweet pepper · Herbs', 'Яйце · Солодкий перець · Зелень'),
    ('Сладкий перец вымойте, нарежьте поперёк кольцами толщиной 1,5 см и уберите семена, зелень мелко порубите. Разогрейте антипригарную сковороду на среднем огне 1–2 минуты без масла, выложите кольца и жарьте 2 минуты, пока они не начнут размягчаться.',
     'Wash the sweet pepper, cut it crosswise into rings 1.5 cm thick and remove the seeds; finely chop the herbs. Heat a non-stick pan over medium heat for 1–2 minutes without oil, lay in the rings and fry for 2 minutes, until they start to soften.',
     'Солодкий перець вимийте, наріжте впоперек кільцями завтовшки 1,5 см і приберіть насіння, зелень дрібно порубайте. Розігрійте антипригарну сковороду на середньому вогні 1–2 хвилини без олії, викладіть кільця й смажте 2 хвилини, доки вони не почнуть м’якнути.'),
    ('Переверните кольца лопаткой и аккуратно разбейте в каждое по яйцу, не повредив желток, и посыпьте солью. Накройте сковороду крышкой, убавьте огонь до слабого и готовьте 5–6 минут, пока белок полностью не схватится, а желток не станет плотным, без жидкой середины.',
     'Turn the rings over with a spatula and carefully crack an egg into each without breaking the yolk and sprinkle with salt. Cover the pan, turn the heat down to low and cook for 5–6 minutes, until the white is fully set and the yolk is firm with no runny centre.',
     'Переверніть кільця лопаткою й обережно розбийте в кожне по яйцю, не пошкодивши жовток, і посипте сіллю. Накрийте сковороду кришкою, зменште вогонь до слабкого й готуйте 5–6 хвилин, доки білок повністю не схопиться, а жовток не стане щільним, без рідкої середини.'),
    ('Переложите глазунью лопаткой на тарелку и посыпьте зеленью.',
     'Lift the eggs onto a plate with the spatula and sprinkle with the herbs.',
     'Перекладіть глазунью лопаткою на тарілку й посипте зеленню.'),
]

data = json.load(open(RECIPES))
recipes = {r['id']: r for r in data['recipes']}
eggs = recipes[EGGS]
eggs.update({
    'title': TEXT[0][0], 'caption': TEXT[1][0], 'mealKinds': [0], 'minutes': 12, 'difficulty': 'easy',
    'estimatedServings': 1, 'imageId': 'Course-photo6_pepper_ring_eggs', 'imageSource': 'bundled', 'visibility': 'public',
    'ingredients': [
        dict(name='Яйцо', amount=100, unit='г', category='Молочные продукты'),
        dict(name='Сладкий перец', amount=80, unit='г', category='Овощи и зелень'),
        dict(name='Зелень', amount=5, unit='г', category='Овощи и зелень'),
        dict(name='Соль', amount=0.5, unit='г', category='Специи и приправы'),
    ],
    'steps': [t[0] for t in TEXT[2:]], 'stepMinutes': [4, 7, 1],
    'stepImageIDs': [None, None, 'Course-photo6_pepper_ring_eggs'],
    'nutrientPreparations': {'Яйцо': 'fried', 'Сладкий перец': 'sauteed', 'Зелень': 'raw', 'Соль': 'raw'},
})
eggs.pop('courseRole', None)
if 'sourceIngredients' in eggs:
    eggs['sourceIngredients'] = [i['name'] for i in eggs['ingredients']]

GREEN_ID = 'bf-green-shakshuka'
GREEN = [
    ('Зелёная шакшука со шпинатом и фетой', 'Green shakshuka with spinach and feta', 'Зелена шакшука зі шпинатом і фетою'),
    ('Яйцо · Шпинат · Фета', 'Egg · Spinach · Feta', 'Яйце · Шпинат · Фета'),
    ('Лук нарежьте мелкими кубиками, чеснок мелко порубите, шпинат промойте и крупно порвите руками. Разогрейте оливковое масло в небольшой сковороде на среднем огне и жарьте лук 4–5 минут, помешивая, пока он не станет мягким; чеснок добавьте за 1 минуту до конца.',
     'Finely dice the onion, finely chop the garlic, rinse the spinach and tear it roughly by hand. Heat the olive oil in a small frying pan over medium heat and fry the onion for 4–5 minutes, stirring, until soft; add the garlic 1 minute before the end.',
     'Цибулю наріжте дрібними кубиками, часник дрібно порубайте, шпинат промийте й великими шматками порвіть руками. Розігрійте оливкову олію в невеликій сковороді на середньому вогні й смажте цибулю 4–5 хвилин, помішуючи, доки вона не стане м’якою; часник додайте за 1 хвилину до кінця.'),
    ('Добавьте шпинат, посыпьте солью и прогревайте 2 минуты, помешивая, пока листья не опадут. Сделайте ложкой углубления по числу яиц и разбейте в каждое по яйцу.',
     'Add the spinach, sprinkle with salt and cook for 2 minutes, stirring, until the leaves wilt. Make a hollow with a spoon for each egg and crack an egg into each.',
     'Додайте шпинат, посипте сіллю й прогрівайте 2 хвилини, помішуючи, доки листя не зів’яне. Зробіть ложкою заглибини за кількістю яєць і розбийте в кожну по яйцю.'),
    ('Накройте сковороду крышкой и готовьте на слабом огне 6–7 минут, пока белок и желток полностью не схватятся. Раскрошите сверху фету и подавайте прямо из сковороды.',
     'Cover the pan and cook over low heat for 6–7 minutes, until the whites and yolks are fully set. Crumble the feta over the top and serve straight from the pan.',
     'Накрийте сковороду кришкою й готуйте на слабкому вогні 6–7 хвилин, доки білок і жовток повністю не схопляться. Покришіть зверху фету й подавайте просто зі сковороди.'),
]
green = {
    'id': GREEN_ID, 'title': GREEN[0][0], 'caption': GREEN[1][0], 'imageId': 'Course-bf-green-shakshuka', 'imageSource': 'bundled',
    'cuisine': 'Средиземноморская', 'minutes': 16, 'difficulty': 'easy', 'kcal': None, 'protein': None,
    'allergens': [], 'allergensVerified': False, 'mealKinds': [0], 'estimatedServings': 1,
    'ingredients': [
        dict(name='Яйцо', amount=100, unit='г', category='Молочные продукты'),
        dict(name='Шпинат', amount=80, unit='г', category='Овощи и зелень'),
        dict(name='Лук', amount=40, unit='г', category='Овощи и зелень'),
        dict(name='Чеснок', amount=3, unit='г', category='Овощи и зелень'),
        dict(name='Фета', amount=25, unit='г', category='Молочные продукты'),
        dict(name='Оливковое масло', amount=5, unit='г', category='Бакалея'),
        dict(name='Соль', amount=0.5, unit='г', category='Специи и приправы'),
    ],
    'steps': [t[0] for t in GREEN[2:]], 'stepMinutes': [6, 3, 7],
    'stepImageIDs': [None, None, 'Course-bf-green-shakshuka'],
    'nutrientPreparations': {'Яйцо': 'fried', 'Шпинат': 'sauteed', 'Лук': 'sauteed', 'Чеснок': 'sauteed',
                             'Фета': 'raw', 'Оливковое масло': 'sauteed', 'Соль': 'raw'},
    'visibility': 'public',
}
if GREEN_ID not in recipes:
    at = next(i for i, r in enumerate(data['recipes']) if r['id'] == 'med-vegetable-frittata') + 1
    data['recipes'].insert(at, green)
for program in data['programs']:
    for key in ('recipeIDs', 'breakfastRecipeIDs'):
        ids = program.setdefault(key, [])
        for rid in (EGGS, GREEN_ID) if key == 'breakfastRecipeIDs' else (GREEN_ID,):
            if rid not in ids: ids.append(rid)
    program['totalRecipeCount'] = len(program['recipeIDs'])
TEXT += GREEN

open(RECIPES, 'w').write(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
for lang, column in (('en', 1), ('uk', 2)):
    path = f'Lad/{lang}.lproj/Localizable.strings'
    s = open(path).read().rstrip('\n') + '\n\n/* Pepper-ring eggs for breakfast, 30 November 2026 */\n'
    for row in TEXT:
        s += '"%s" = "%s";\n' % (row[0], row[column])
    open(path, 'w').write(s)
print('breakfasts', len(data['programs'][0]['breakfastRecipeIDs']), 'course', len(data['programs'][0]['recipeIDs']))
