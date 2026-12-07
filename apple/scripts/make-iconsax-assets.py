#!/usr/bin/env python3
# Rebuilds every Iconsax icon in Assets.xcassets from the Bulk variant of iconsax-react-native (MIT).
# Needs swiftdraw (brew install swiftdraw).
# Usage: npm pack iconsax-react-native@0.0.8 && tar xzf iconsax-react-native-0.0.8.tgz
#        python3 apple/scripts/make-iconsax-assets.py package/dist/esm
import json, os, re, shutil, subprocess, sys, tempfile

CATALOG = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'App/Resources/Assets.xcassets')

# Vector template image sets, sized by the view. Names are stored in Core's categories and spending groups.
DRAWN_ICONS = {
    'add-circle': 'AddCircle', 'arrow-down': 'ArrowDown2', 'arrow-right': 'ArrowRight2',
    'arrow-swap-horizontal': 'ArrowSwapHorizontal', 'arrow-up': 'ArrowUp2', 'bag': 'ShoppingBag', 'brush': 'Brush2',
    'car': 'Car', 'cart': 'ShoppingCart', 'category': 'Category', 'clipboard-text': 'ClipboardText',
    'close-circle': 'CloseCircle', 'dollar-circle': 'DollarCircle', 'export': 'Export', 'happy-emoji': 'Happyemoji',
    'health': 'Health', 'lock': 'Lock', 'money-receive': 'MoneyRecive', 'money-send': 'MoneySend',
    'receipt': 'Receipt21', 'reserve': 'Reserve', 'sms': 'Sms', 'swap': 'ArrowSwapHorizontal',
    'video-play': 'VideoPlay',
}
# Fixed-size template PNGs: UIKit sizes toolbar and menu images by their pixels, not by the view.
TOOLBAR_ICONS = {
    'add': 'Add', 'arrow-square-down': 'ArrowSquareDown', 'arrow-square-left': 'ArrowSquareLeft',
    'arrow-square-right': 'ArrowSquareRight', 'arrow-square-up': 'ArrowSquareUp', 'clipboard-import': 'ClipboardImport', 'edit': 'Edit2', 'home': 'Home2',
    'logout': 'Logout', 'money-send': 'MoneySend', 'more': 'More', 'percentage-circle': 'PercentageCircle',
    'profile-circle': 'ProfileCircle', 'setting': 'Setting2', 'tick-circle': 'TickCircle', 'trash': 'Trash',
    'user-add': 'UserAdd',
}
# Custom SF Symbols, which scale with the text next to them.
SYMBOLS = {'arrow-down': 'ArrowDown2', 'document-copy': 'DocumentCopy', 'export-square': 'ExportSquare', 'scan': 'Scan'}

TOOLBAR_POINTS = '22x22'
# Iconsax draws inside a 2-unit margin on its 24-unit grid; aligning on that keeps every symbol the same size.
SYMBOL_INSETS = '2,2,2,2'
XCODE_INFO = {'author': 'xcode', 'version': 1}
TEMPLATE = {'template-rendering-intent': 'template'}
PATH_ELEMENT = re.compile(r'createElement\(Path, \{(.*?)\}\)', re.S)


def bulk_paths(esm_dir, component):
    source = open(f'{esm_dir}/{component}.js').read()
    bulk = source.split('var Bulk = ')[1].split('var Linear = ')[0]
    paths = []
    for attributes in PATH_ELEMENT.findall(bulk):
        opacity = re.search(r'opacity: "(.*?)"', attributes)
        paths.append((re.search(r'd: "(.*?)"', attributes).group(1), opacity.group(1) if opacity else None))
    if not paths:
        raise SystemExit(f'{component}: no Bulk paths')
    return paths


def svg(paths):
    elements = ''.join(f'<path d="{d}" fill="#000"' + (f' opacity="{float(o)}"' if o else '') + '/>' for d, o in paths)
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{elements}</svg>\n'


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


def swiftdraw(*args):
    subprocess.run(['swiftdraw', *args, '--quiet'], check=True)


def make_drawn(esm_dir):
    folder = fresh_folder('Iconsax Bulk')
    for key, component in DRAWN_ICONS.items():
        name = f'iconsax-bulk-{key}'
        imageset = os.path.join(folder, f'{name}.imageset')
        os.makedirs(imageset)
        with open(os.path.join(imageset, f'{name}.svg'), 'w') as f:
            f.write(svg(bulk_paths(esm_dir, component)))
        write_json(os.path.join(imageset, 'Contents.json'), {
            'images': [{'filename': f'{name}.svg', 'idiom': 'universal'}],
            'info': XCODE_INFO,
            'properties': {'preserves-vector-representation': True, **TEMPLATE},
        })


def make_toolbar(esm_dir, scratch):
    folder = fresh_folder('Iconsax Toolbar')
    for key, component in TOOLBAR_ICONS.items():
        name = f'iconsax-{key}'
        source = os.path.join(scratch, f'{name}.svg')
        with open(source, 'w') as f:
            f.write(svg(bulk_paths(esm_dir, component)))
        imageset = os.path.join(folder, f'{name}.imageset')
        os.makedirs(imageset)
        images = []
        for scale, suffix in (('1x', ''), ('2x', '@2x'), ('3x', '@3x')):
            swiftdraw(source, '--format', 'png', '--size', TOOLBAR_POINTS, '--scale', scale,
                      '--output', os.path.join(imageset, f'{name}{suffix}.png'))
            images.append({'filename': f'{name}{suffix}.png', 'idiom': 'universal', 'scale': scale})
        write_json(os.path.join(imageset, 'Contents.json'), {'images': images, 'info': XCODE_INFO, 'properties': TEMPLATE})


# swiftdraw drops path opacity, so the faded paths become secondary layers of a hierarchical symbol.
def layer_symbol(symbol_svg, paths):
    layers = [f'monochrome-{i} hierarchical-{i}:{"secondary" if opacity else "primary"}'
              for i, (_, opacity) in enumerate(paths)]

    def tag_group(group):
        tagged = iter(layers)
        body = re.sub(r'<path ', lambda _: f'<path class="{next(tagged)}" ', group.group(2))
        if body.count('<path ') != len(layers):
            raise SystemExit('swiftdraw changed the number of paths')
        return group.group(1) + body + group.group(3)

    return re.sub(r'(<g id="(?:Ultralight|Regular|Black)-S"[^>]*>)(.*?)(</g>)', tag_group, symbol_svg, flags=re.S)


def make_symbols(esm_dir, scratch):
    folder = fresh_folder('Iconsax Symbols')
    for key, component in SYMBOLS.items():
        name = f'iconsax-{key}'
        paths = bulk_paths(esm_dir, component)
        source = os.path.join(scratch, f'{name}-symbol-source.svg')
        with open(source, 'w') as f:
            f.write(svg(paths))
        symbolset = os.path.join(folder, f'{name}.symbolset')
        os.makedirs(symbolset)
        output = os.path.join(symbolset, f'{name}.svg')
        swiftdraw(source, '--format', 'sfsymbol', '--insets', SYMBOL_INSETS, '--output', output)
        with open(output) as f:
            layered = layer_symbol(f.read(), paths)
        with open(output, 'w') as f:
            f.write(layered)
        write_json(os.path.join(symbolset, 'Contents.json'),
                   {'info': XCODE_INFO, 'symbols': [{'filename': f'{name}.svg', 'idiom': 'universal'}]})


def main(esm_dir):
    make_drawn(esm_dir)
    with tempfile.TemporaryDirectory() as scratch:
        make_toolbar(esm_dir, scratch)
        make_symbols(esm_dir, scratch)
    shutil.rmtree(os.path.join(CATALOG, 'Iconsax Outline'), ignore_errors=True)


main(sys.argv[1])
