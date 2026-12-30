"""Generates sagitt.puppy's 'sluts' UI art set through the local ComfyUI (127.0.0.1:8188).

Usage: python -I tool/generate_ui_art.py OUT_DIR [name ...]   (no names = all)
Writes OUT_DIR/<name>.png at generation size, for assets/ui/sluts/<name>.webp.
Review every picture, then crop to the asset's ratio, resize and save as webp.

SLUTS_COVER=latex (default) or slime picks what covers the people.

Rules kept by the prompts: every person is a slim but clearly adult man
(tall, adult proportions) covered head to toe in black latex or slime, with
no skin and no face, and LoRAs trained on youthful "otoko no ko" or femboy data are never
used; no LoRA is needed for the latex set.
"""
import json
import os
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
# Every person is a slim but clearly adult man, covered from head to toe in
# black latex or slime: no skin and no face. LoRAs trained on youthful
# "otoko no ko" or femboy data are never used.
COVERS = {
    'latex': (
        '(entire body covered in shiny black latex:1.7), (black latex catsuit covering arms, legs, crotch and ass:1.5), '
        '(black latex hood covering the whole head, featureless head, no face:1.4), '
        'black latex gloves, no exposed skin, glossy neon reflections on latex, '
    ),
    'slime': (
        '(entire body covered in black slime:1.5), thick dripping black goo '
        'coating every inch, (featureless goo-covered head, no face:1.4), '
        'glossy, no exposed skin, '
    ),
}
COVER = os.environ.get('SLUTS_COVER', 'latex')
MAN = (
    '1boy, solo, male focus, crossdressing, '
    '(adult man, 25 years old, adult proportions:1.4), tall, long legs, '
    'slender, slim waist, narrow hips, ' + COVERS[COVER]
)
NEG = (
    '(loli, shota, child, teen, young, petite, short, chibi, childlike, '
    'school uniform, small hands, baby face:1.6), '
    '(muscular, bodybuilder, abs:1.3), (1girl, breasts:1.4), '
    '(face, eyes, eyelashes, lips, nose, mouth, hair, ear:1.5), '
    '(skin, exposed skin, bare skin, pale skin, flesh, white body, white skin:1.6), '
    '(multiple people, crowd, spectator, mannequin, skull, monster:1.6), '
    '(text, letters, words:1.4), '
    '3d, realistic, photo, censored, worst quality, low quality, lowres, '
    '(overexposed, washed out, monochrome:1.4), '
    'jpeg artifacts, signature, watermark, logo, bad hands, extra digits, '
    'extra limbs, deformed, blurry'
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

CARD = (1216, 768)    # cards and sidebar, resized to 960x600 / 640x400
HERO = (1344, 768)
SQUARE = (1024, 1024)  # trophies, resized to 384x384

OBJ = '(no humans:1.4), still life, nsfw, '

SPECS = {
    # ---- 'sluts' set: a clearly adult sissy in head-to-toe black latex;
    # lingerie, plugs and the cage are worn over the latex
    'hero': (HERO, True, None,
        'luxurious dark boudoir, canopy bed with black satin sheets, candles, '
        'glowing neon heart on the wall, kneeling on the bed seen from behind, '
        '(lower body, ass focus, close-up:1.5), (upper body out of frame:1.4), '
        'pink lace thong, garter belt, pink '
        'thighhighs, butt plug with a pink jewel, arched back'),
    'card_tasks': (CARD, True, None,
        'empty dark casino, glowing neon roulette table, (solo, one person:1.6), '
        '(close-up of thighs and crotch:1.5), (lower body only:1.5), sitting on '
        'the edge of the table, pink lace panties with a small bulge, pink '
        'thighhighs, garter belt'),
    'card_phrases': (CARD, True, None,
        'empty dark bedroom, glowing neon lips on the wall, (solo:1.5), kneeling '
        'on the bed, (lower body, crotch focus:1.3), pink babydoll over the '
        'latex, (metal chastity cage locked over the black latex crotch:1.5), '
        'pink panties pulled down'),
    'card_trophies': (CARD, True, None,
        'empty dark trophy hall, golden trophy on a glowing pedestal, standing '
        'beside it seen from behind, (lower body, ass focus:1.3), shiny pink '
        'latex corset, pink thong, high heels'),
    'card_academy': (CARD, True, None,
        'dark candlelit library, sitting on a wooden desk with legs spread, '
        '(crotch focus, thighs:1.3), pink lace panties, small bulge, garter '
        'belt, black lace stockings, pink dildo standing on the desk'),
    'card_chastity': (CARD, True, None,
        'dark bedroom, close-up, (crotch focus:1.3), (metal chastity cage '
        'locked over the black latex crotch:1.5), latex-covered bulge, padlock, '
        'pink lace panties pulled aside, garter belt, pink thighhighs, key on a '
        'pink ribbon'),
    'card_progress': (CARD, True, None,
        'empty dark stage, glowing neon pole, holding the pole seen from '
        'behind, (lower body, ass focus:1.3), pink thong, platform high heels'),
    'card_library': (CARD, True, None,
        'dark lounge, large glowing screen, lying on a velvet couch seen from '
        'behind, (lower body, ass focus:1.3), pink thong, black lace stockings'),
    'card_settings': (CARD, True, None,
        '(solo, only one person, alone:1.7), dark dressing room, standing seen '
        'from behind in front of a vanity mirror, dildos and butt plugs on the '
        'vanity, (lower body:1.3), pink corset, garter belt, pink panties, '
        'high heels'),
    'card_training': (CARD, True, None,
        'dark studio, neon lines on the floor, yoga mat, on all fours seen from '
        'behind, (lower body, ass focus:1.3), pink panties pulled aside, butt '
        'plug, pink thighhighs'),
    'sidebar_mascot': (CARD, False, None,
        '(no humans:1.4), still life, pink metal chastity cage with a heart '
        'padlock and a key on a pink ribbon, lying on a black velvet cushion'),

    # ---- trophies for the set (assets/ui/sluts/trophies/), toys only.
    # Anal, prostate, style, progress and chastity are left to the shared
    # trophies: the model turns those toys into bodies.
    'trophy_training': (SQUARE, False, None,
        OBJ + 'pink suction cup dildo stuck to a mirror, metronome, glowing'),
    'trophy_academy': (SQUARE, False, None,
        OBJ + 'pink dildo standing on an open book, candles'),
    'trophy_public': (SQUARE, False, None,
        OBJ + 'pink remote control egg vibrator with its remote, glowing'),
    'trophy_oral': (SQUARE, False, None,
        OBJ + 'realistic dildo with a suction cup, pink lipstick marks on the '
        'shaft, glowing'),
    'trophy_cuckold': (SQUARE, False, None,
        OBJ + 'huge dildo standing next to a tiny chastity cage, glowing'),
    'trophy_pegging': (SQUARE, False, None,
        OBJ + 'black leather strap-on harness with a pink dildo, glowing'),
    'trophy_collection': (SQUARE, False, None,
        OBJ + 'open drawer full of dildos, vibrators and butt plugs, glowing'),
    'trophy_extreme': (SQUARE, False, None,
        OBJ + 'huge fantasy dildo, anal beads, spreader bar, glowing'),
    'trophy_default': (SQUARE, False, None,
        OBJ + 'magic wand vibrator, neon glow'),
}


def workflow(name, size, people, lora, subject, seed):
    width, height = size
    negative = NEG if people else NEG_OBJECTS
    positive = STYLE + (MAN if people else '') + subject
    graph = {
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
    if lora:
        graph['8'] = {'class_type': 'LoraLoader',
                      'inputs': {'lora_name': lora[0], 'strength_model': lora[1],
                                 'strength_clip': lora[1],
                                 'model': ['1', 0], 'clip': ['1', 1]}}
        graph['2']['inputs']['clip'] = ['8', 1]
        graph['3']['inputs']['clip'] = ['8', 1]
        graph['5']['inputs']['model'] = ['8', 0]
    return graph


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
        size, people, lora, subject = SPECS[name]
        prompt_id = json.loads(call('/prompt', {
            'prompt': workflow(name, size, people, lora, subject, seed_base * 100 + i),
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
