#!/usr/bin/env python3
# Rebuilds the Iconsax icons in apple/App/Resources/Assets.xcassets from the Expo app's sources:
#   - drawn icons (src/components/iconsax-bulk-paths.ts, iconsax-outline-paths.ts) as template SVG image sets,
#     keeping each path's opacity so a tint draws the two-tone look react-native-svg drew;
#   - toolbar and menu PNGs (assets/icons) as template image sets;
#   - custom SF Symbols (assets/symbols) copied as symbol sets.
# Usage: python3 apple/scripts/make-icon-assets.py
import json, os, re, shutil

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CATALOG = os.path.join(ROOT, 'apple/App/Resources/Assets.xcassets')
XCODE_INFO = {'author': 'xcode', 'version': 1}
TEMPLATE_PROPERTIES = {'template-rendering-intent': 'template'}

ICON_ENTRY = re.compile(r"^  (\w+): \[\n(.*?)^  \],", re.M | re.S)
PATH_ENTRY = re.compile(r"\{\s*d: '([^']*)',?(?:\s*opacity: ([0-9.]+),?)?\s*\}")


def kebab(name):
    return re.sub(r'(?<=[a-z0-9])([A-Z])', r'-\1', name).lower()


def write_json(path, value):
    with open(path, 'w') as f:
        json.dump(value, f, indent=2)
        f.write('\n')


def fresh_folder(name):
    folder = os.path.join(CATALOG, name)
    shutil.rmtree(folder, ignore_errors=True)
    os.makedirs(folder)
    write_json(os.path.join(folder, 'Contents.json'), {'info': XCODE_INFO})
    return folder


def drawn_icons(source_file):
    source = open(os.path.join(ROOT, source_file)).read()
    icons = {}
    for name, body in ICON_ENTRY.findall(source):
        icons[name] = PATH_ENTRY.findall(body)
        if not icons[name]:
            raise SystemExit(f'{source_file}: no paths parsed for {name}')
    return icons


def path_opacity(opacity):
    return f' opacity="{opacity}"' if opacity else ''


def svg(paths):
    elements = ''.join(f'<path d="{d}" fill="#000"{path_opacity(opacity)}/>' for d, opacity in paths)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{elements}</svg>\n'


def make_drawn(folder_name, variant, source_file):
    folder = fresh_folder(folder_name)
    for name, paths in drawn_icons(source_file).items():
        asset = f'iconsax-{variant}-{kebab(name)}'
        imageset = os.path.join(folder, f'{asset}.imageset')
        os.makedirs(imageset)
        with open(os.path.join(imageset, f'{asset}.svg'), 'w') as f:
            f.write(svg(paths))
        write_json(os.path.join(imageset, 'Contents.json'), {
            'images': [{'filename': f'{asset}.svg', 'idiom': 'universal'}],
            'info': XCODE_INFO,
            'properties': {'preserves-vector-representation': True, **TEMPLATE_PROPERTIES},
        })


def make_toolbar_pngs():
    folder = fresh_folder('Iconsax Toolbar')
    source = os.path.join(ROOT, 'assets/icons')
    for file in sorted(os.listdir(source)):
        if not file.endswith('.png') or '@' in file:
            continue
        asset = file[:-4]
        imageset = os.path.join(folder, f'{asset}.imageset')
        os.makedirs(imageset)
        images = []
        for scale, suffix in (('1x', ''), ('2x', '@2x'), ('3x', '@3x')):
            shutil.copyfile(os.path.join(source, f'{asset}{suffix}.png'), os.path.join(imageset, f'{asset}{suffix}.png'))
            images.append({'filename': f'{asset}{suffix}.png', 'idiom': 'universal', 'scale': scale})
        write_json(os.path.join(imageset, 'Contents.json'),
                   {'images': images, 'info': XCODE_INFO, 'properties': TEMPLATE_PROPERTIES})


def copy_symbols():
    folder = fresh_folder('Iconsax Symbols')
    source = os.path.join(ROOT, 'assets/symbols')
    for symbolset in sorted(os.listdir(source)):
        if symbolset.endswith('.symbolset'):
            shutil.copytree(os.path.join(source, symbolset), os.path.join(folder, symbolset))


make_drawn('Iconsax Bulk', 'bulk', 'src/components/iconsax-bulk-paths.ts')
make_drawn('Iconsax Outline', 'outline', 'src/components/iconsax-outline-paths.ts')
make_toolbar_pngs()
copy_symbols()
