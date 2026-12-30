"""Generates Sagitt.Dom's UI art through the local ComfyUI (127.0.0.1:8188).

Usage: python -I tool/generate_ui_art.py OUT_DIR [name ...]  (no names = all)
Writes OUT_DIR/<name>.png at generation size. Review every picture, then crop,
resize and save it as assets/art/<name>.webp.

The graph follows the user's "!Cloude" ComfyUI workflow (checkpoint, clip
skip 2, its three style LoRAs, perturbed attention guidance, sampler and
quality prompts) without its character prompt and face detailer: every
person here is a clearly adult figure without a face, and most pictures show
objects only.
"""
import json
import sys
import time
import urllib.parse
import urllib.request

API = 'http://127.0.0.1:8188'
CKPT = 'UnholyDesireMixSinisterAesthetic_V9_Illustrious.safetensors'
LORAS = [
    ('add-detail-xl.safetensors', 0.7),
    ('better_d_style_pixiv7.safetensors', 0.65),
    ('S1 Dramatic Lighting Illustrious_V2.safetensors', 0.6),
]

QUALITY = (
    '(masterpiece:1.2), best quality, amazing quality, newest, very aesthetic, '
    'highres, 8K, volumetric_lighting, depth of field, background blur, '
    'addmicrodetails, s1_dram, perspective, better_d, '
)
STYLE = (
    'dark luxurious room, black background, deep shadows, glowing crimson red '
    'neon light, red rim light, black leather and gold, dominant mood, '
)
PERSON = (
    'solo, (mature adult woman, 35 years old, adult proportions:1.4), tall, '
    'long legs, (head out of frame:1.5), (lower body:1.3), (faceless:1.3), '
)
NEGATIVE = (
    '3d, realistic, censored, worst quality, low quality, normal quality, '
    'lowres, jpeg artifacts, artistic error, multiple views, signature, '
    'watermark, artist name, bad hands, extra digits, extra legs, displeasing, '
    'worst aesthetic, old, early, '
    '(loli, shota, child, teen, young, petite, chibi, childlike:1.6), '
    '(face, eyes, lips, head, hair:1.4), (multiple people, crowd, second person, kneeling person, nude person:1.6), '
    '(text, letters, words:1.4), (animal, creature, monster:1.5), '
    '(overexposed, washed out, monochrome:1.3)'
)
OBJECTS = '(no humans:1.4), still life, '

BANNER = (1792, 768)
SQUARE = (1024, 1024)

SPECS = {
    'hero': (BANNER, True,
        '(solo, only one person, alone in the room:1.6), sitting on a black leather throne, legs crossed, black latex thigh-high '
        'boots with high heels, black latex gloves, holding a leather leash that '
        'leads out of frame, riding crop resting on the armrest'),
    'card_session': (BANNER, False,
        'ornate golden keys on a ring and a small padlock on black velvet, '
        'glowing'),
    'card_orders': (BANNER, False,
        'black leather notebook open on a desk, fountain pen, riding crop lying '
        'across the page, candle'),
    'card_discipline': (BANNER, False,
        'leather riding crop, plain smooth wooden paddle and leather cuffs '
        'laid out on a black table, (blank surfaces, no writing:1.4)'),
    'card_toy': (BANNER, False,
        'smartphone on black satin with a glowing slider on the screen, a pink '
        'vibrator next to it, glowing'),
    'card_suggestions': (BANNER, False,
        'sealed envelope with a red wax seal lying on a black leather collar, '
        'candlelight'),
    'card_history': (BANNER, False,
        'old open ledger with handwritten lines, quill pen, candle, dark desk'),
    'card_connection': (BANNER, False,
        'two smartphones lying apart on a dark table, a glowing crimson thread '
        'of light connecting them'),
    'icon': (SQUARE, False,
        'emblem, a golden key crossed with a riding crop inside a crimson neon '
        'ring, centered, symmetrical, black background'),
}


def workflow(name, size, person, subject, seed):
    width, height = size
    positive = QUALITY + STYLE + (PERSON if person else OBJECTS) + subject
    graph = {
        '1': {'class_type': 'CheckpointLoaderSimple',
              'inputs': {'ckpt_name': CKPT}},
    }
    model, clip = ['1', 0], ['1', 1]
    for i, (lora, strength) in enumerate(LORAS):
        key = str(10 + i)
        graph[key] = {'class_type': 'LoraLoader',
                      'inputs': {'lora_name': lora,
                                 'strength_model': strength,
                                 'strength_clip': 1.0,
                                 'model': model, 'clip': clip}}
        model, clip = [key, 0], [key, 1]
    graph.update({
        '20': {'class_type': 'CLIPSetLastLayer',
               'inputs': {'stop_at_clip_layer': -2, 'clip': clip}},
        '21': {'class_type': 'PerturbedAttentionGuidance',
               'inputs': {'scale': 2.5, 'model': model}},
        '2': {'class_type': 'CLIPTextEncode',
              'inputs': {'text': positive, 'clip': ['20', 0]}},
        '3': {'class_type': 'CLIPTextEncode',
              'inputs': {'text': NEGATIVE, 'clip': ['20', 0]}},
        '4': {'class_type': 'EmptyLatentImage',
              'inputs': {'width': width, 'height': height, 'batch_size': 1}},
        '5': {'class_type': 'KSampler',
              'inputs': {'seed': seed, 'steps': 34, 'cfg': 4.3,
                         'sampler_name': 'euler_ancestral',
                         'scheduler': 'karras', 'denoise': 1.0,
                         'model': ['21', 0], 'positive': ['2', 0],
                         'negative': ['3', 0], 'latent_image': ['4', 0]}},
        '6': {'class_type': 'VAEDecode',
              'inputs': {'samples': ['5', 0], 'vae': ['1', 2]}},
        # A preview lands in ComfyUI's temp folder, not the user's outputs.
        '7': {'class_type': 'PreviewImage', 'inputs': {'images': ['6', 0]}},
    })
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
        size, person, subject = SPECS[name]
        prompt_id = json.loads(call('/prompt', {
            'prompt': workflow(name, size, person, subject, seed_base * 100 + i),
        }))['prompt_id']
        while True:
            history = json.loads(call('/history/' + prompt_id))
            if prompt_id in history:
                break
            time.sleep(2)
        status = history[prompt_id].get('status', {})
        if status.get('status_str') == 'error':
            print('error', name, json.dumps(status)[:400], flush=True)
            continue
        image = history[prompt_id]['outputs']['7']['images'][0]
        query = urllib.parse.urlencode({
            'filename': image['filename'],
            'subfolder': image['subfolder'],
            'type': image['type'],
        })
        with open(f'{out}/{name}.png', 'wb') as f:
            f.write(call('/view?' + query))
        print('done', name, flush=True)


if __name__ == '__main__':
    main()
