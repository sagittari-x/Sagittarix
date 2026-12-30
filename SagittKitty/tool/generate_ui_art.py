"""Generates sagitt.kitty's UI art through the local ComfyUI (127.0.0.1:8188).

Usage: python -I tool/generate_ui_art.py OUT_DIR [name ...]  (no names = all)
Writes OUT_DIR/<group>__<name>.png at generation size; names are
<group>__<file> for assets/ui/<group>/<file>.webp. Review every picture,
then crop to the asset's ratio, resize and save it as webp.

Rules kept by the prompts: every woman is clearly adult and shown without a
face, and animals never share a picture with sex toys or lingerie.
"""
import json
import sys
import time
import urllib.parse
import urllib.request

API = 'http://127.0.0.1:8188'
CKPT = 'UnholyDesireMixSinisterAesthetic_V9_Illustrious.safetensors'

STYLE = (
    '(masterpiece:1.2), best quality, amazing quality, very aesthetic, '
    'dark fantasy illustration, anime style, black background, deep shadows, '
    'glowing neon violet and hot pink light, purple rim light, '
    'volumetric lighting, moody, erotic atmosphere, '
)
# Every woman is clearly adult and shown without a face.
WOMAN = (
    'mature adult woman, 30 years old, voluptuous, curvy, wide hips, '
    'large breasts, thick thighs, (head out of frame:1.5), '
    '(neck down:1.3), (faceless:1.3), '
)
NEG = (
    '(loli, child, teen, young, petite, flat chest, small breasts, '
    'childlike, school uniform, chibi:1.5), '
    '(face, eyes, closed eyes, eyelashes, head, hair, ear, lips, nose:1.5), '
    '(multiple people, crowd, spectator, man, male, mannequin, skull, '
    'monster:1.6), (text, letters, words:1.4), '
    '3d, realistic, photo, censored, worst quality, low quality, '
    'lowres, jpeg artifacts, signature, watermark, text, logo, bad hands, '
    'extra digits, extra limbs, deformed, blurry'
)
NEG_NO_PEOPLE = NEG + ', (1girl, woman, person, human, body, skin:1.4)'
# Sex toys and lingerie never share a picture with an animal. Objects keep
# no face terms, so a neon lips sign can still be drawn.
NEG_OBJECTS = (
    '(1girl, woman, person, human, body, skin, multiple people:1.5), '
    '(animal, cat, dog, wolf, horse, pet, creature, monster, furry:1.7), '
    '(text, letters, words:1.4), 3d, realistic, photo, worst quality, '
    'low quality, lowres, jpeg artifacts, signature, watermark, logo, blurry'
)
NEG_MASCOT = NEG_NO_PEOPLE + (
    ', (sex toy, vibrator, dildo, butt plug, lingerie, panties, nsfw, '
    'nude:1.5)'
)

CARD = (1216, 768)    # cards and sidebar, resized to 960x600 / 640x400
HERO = (1344, 768)
SQUARE = (1024, 1024)  # trophies, resized to 384x384

OBJ = '(no humans:1.4), still life, nsfw, '

SPECS = {
    # ---- places: scenes, with a faceless adult woman in most of them
    'places__hero': (HERO, True,
        'luxurious dark boudoir, canopy bed with black satin sheets, candles, glowing neon heart on the wall, 1girl lying face down on the bed seen from behind, (lower body, ass focus:1.3), black lace thong, garter belt, fishnet stockings, black fluffy tail butt plug, round ass, arched back'),
    'places__card_tasks': (CARD, True,
        'empty dark casino room, glowing neon roulette table, solo, 1girl sitting on the edge of the roulette table, (lower body, thighs focus:1.3), crossed legs, black latex thigh-high boots, lace panties, hand with long black nails on thigh'),
    'places__card_phrases': (CARD, True,
        'empty dark bedroom, glowing neon lips on the wall, solo, 1girl kneeling on the bed seen from behind, (lower body, ass focus:1.3), sheer black babydoll, thong, round ass, hands tied behind back'),
    'places__card_trophies': (CARD, True,
        'empty dark trophy hall with columns, golden trophy on a glowing pedestal, solo, 1girl standing beside it seen from behind, (lower body, ass focus:1.3), shiny black latex bodysuit, high heels, hand on hip'),
    'places__card_academy': (CARD, True,
        'dark candlelit library, bookshelves, 1girl sitting on a wooden desk, '
        '(lower body, thighs focus:1.3), black lace panties, garter belt, '
        'stockings, spread legs, '
        'open book on her lap, pink vibrator on the desk'),
    'places__card_progress': (CARD, True,
        'empty dark stage, glowing neon pole, solo, 1girl climbing the pole seen from behind, (lower body, ass focus:1.3), black thong, platform high heels, toned legs, round ass'),
    'places__card_library': (CARD, True,
        'dark lounge, large glowing screen on the wall, 1girl lying on a velvet '
        'couch seen from behind, (lower body, ass focus:1.3), black thong, '
        'stockings, round ass'),
    'places__card_settings': (CARD, True,
        'dark dressing room, vanity table with collars, leather cuffs, leash '
        'and sex toys, lingerie on hangers, 1girl in a black corset, '
        '(lower body, hips focus:1.3), garter belt, stockings, high heels'),
    'places__card_training': (CARD, True,
        'dark studio with neon lines on the floor, yoga mat, 1girl doing a hip '
        'bridge pose seen from the side, (lower body, hips focus:1.3), glossy '
        'black latex leggings, hips raised, thick thighs'),
    'places__sidebar_mascot': (CARD, False,
        'sleek black cat with glowing violet eyes and a neon pink collar with '
        'a bell, sitting on a velvet cushion'),

    # ---- objects: still lifes of the same themes
    'objects__hero': (HERO, False,
        OBJ + 'black leather collar with a bell, pink vibrator, butt plug with a black fluffy tail, black lace panties, on black satin bed sheet, glowing neon heart, rose petals'),
    'objects__card_tasks': (CARD, False,
        OBJ + 'glowing neon roulette wheel on a casino table, handcuffs, pink vibrator, black lace panties, dice'),
    'objects__card_phrases': (CARD, False,
        OBJ + 'glowing neon lips, red lipstick, black lace panties on a satin pillow'),
    'objects__card_trophies': (CARD, False,
        OBJ + 'golden trophy cup on a pedestal, black lace panties hanging from the cup, glowing'),
    'objects__card_academy': (CARD, False,
        OBJ + 'open book on a library desk, pink dildo lying on the book, candles, bookshelf'),
    'objects__card_progress': (CARD, False,
        OBJ + 'golden hourglass with glowing pink sand, black leather riding crop, handcuffs'),
    'objects__card_library': (CARD, False,
        OBJ + 'smartphone with a play button on screen, black lace panties, pink vibrator, on a velvet sofa'),
    'objects__card_settings': (CARD, False,
        OBJ + 'vanity mirror, leather collar, leash, leather handcuffs, nipple clamps, hanging on hooks, glowing'),
    'objects__card_training': (CARD, False,
        OBJ + 'pink kegel balls, metronome, on a yoga mat, glowing'),
    'objects__sidebar_mascot': (CARD, False,
        'black cat silhouette with glowing violet eyes and a neon pink collar '
        'with a bell, curled up on a neon crescent moon'),

    # ---- trophies
    'trophies__academy': (SQUARE, False,
        OBJ + 'stack of books, pink dildo on top, candles, glowing'),
    'trophies__collection': (SQUARE, False,
        OBJ + 'open treasure chest full of sex toys, butt plugs, dildos, handcuffs, collars, lace panties, glowing'),
    'trophies__default': (SQUARE, False,
        'round golden medal with a star, neon glow'),
    'trophies__progress': (SQUARE, False,
        'golden hourglass with glowing pink sand and a black whip'),
    'trophies__style': (SQUARE, False,
        'black lace lingerie set, garter belt and stockings on a hanger, '
        'neon glow'),
    'trophies__training': (SQUARE, False,
        OBJ + 'pink kegel balls in a wine glass, glowing'),
}


def workflow(name, size, people, subject, seed):
    width, height = size
    negative = (NEG if people
                else NEG_MASCOT if 'mascot' in name else NEG_OBJECTS)
    positive = STYLE + (WOMAN if people else '(no humans:1.3), ') + subject
    return {
        '1': {'class_type': 'CheckpointLoaderSimple',
              'inputs': {'ckpt_name': CKPT}},
        '2': {'class_type': 'CLIPTextEncode',
              'inputs': {'text': positive, 'clip': ['1', 1]}},
        '3': {'class_type': 'CLIPTextEncode',
              'inputs': {'text': negative,
                         'clip': ['1', 1]}},
        '4': {'class_type': 'EmptyLatentImage',
              'inputs': {'width': width, 'height': height, 'batch_size': 1}},
        '5': {'class_type': 'KSampler',
              'inputs': {'seed': seed, 'steps': 30, 'cfg': 5.0,
                         'sampler_name': 'euler_ancestral',
                         'scheduler': 'karras', 'denoise': 1.0,
                         'model': ['1', 0], 'positive': ['2', 0],
                         'negative': ['3', 0], 'latent_image': ['4', 0]}},
        '6': {'class_type': 'VAEDecode',
              'inputs': {'samples': ['5', 0], 'vae': ['1', 2]}},
        # A preview lands in ComfyUI's temp folder, not the user's outputs.
        '7': {'class_type': 'PreviewImage', 'inputs': {'images': ['6', 0]}},
    }


def call(path, body=None):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        API + path, data=data, headers={'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read()


def main():
    out = sys.argv[1]
    names = sys.argv[2:] or list(SPECS)
    seed_base = int(time.time()) % 1000000
    for i, name in enumerate(names):
        size, people, subject = SPECS[name]
        prompt_id = json.loads(call('/prompt', {
            'prompt': workflow(name, size, people, subject, seed_base * 100 + i),
        }))['prompt_id']
        while True:
            history = json.loads(call('/history/' + prompt_id))
            if prompt_id in history:
                break
            time.sleep(2)
        outputs = history[prompt_id]['outputs']['7']['images'][0]
        query = urllib.parse.urlencode({
            'filename': outputs['filename'],
            'subfolder': outputs['subfolder'],
            'type': outputs['type'],
        })
        with open(f'{out}/{name}.png', 'wb') as f:
            f.write(call('/view?' + query))
        print('done', name, flush=True)


if __name__ == '__main__':
    main()
