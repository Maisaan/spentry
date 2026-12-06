# Regenerates the native Iconsax icons: template PNGs (assets/icons) for toolbars and menus, and custom
# SF Symbols (assets/symbols) for SwiftUI. Needs swiftdraw (brew install swiftdraw).
# Usage: npm pack iconsax-react-native@0.0.8 && tar xzf iconsax-react-native-0.0.8.tgz
#        python3 scripts/make-iconsax-icons.py package/dist/esm
import json, os, re, subprocess, sys, tempfile

TOOLBAR_ICONS = {
    'add': 'Add', 'arrow-left': 'ArrowLeft2', 'arrow-right': 'ArrowRight2', 'clipboard-import': 'ClipboardImport',
    'edit': 'Edit2', 'home': 'Home2', 'logout': 'Logout', 'money-send': 'MoneySend', 'more': 'More',
    'percentage-circle': 'PercentageCircle', 'profile-circle': 'ProfileCircle', 'setting': 'Setting2',
    'trash': 'Trash', 'user-add': 'UserAdd',
}
SYMBOLS = {
    'add-circle': 'AddCircle', 'arrow-down': 'ArrowDown2', 'check': 'Check', 'document-copy': 'DocumentCopy',
    'export-square': 'ExportSquare', 'scan': 'Scan',
}
TOOLBAR_POINTS = '22x22'
# Iconsax draws inside a 2-unit margin on its 24-unit grid; aligning on that keeps every symbol the same size.
SYMBOL_INSETS = '2,2,2,2'


def outline_svg(esm_dir, component, out_dir):
    source = open(f'{esm_dir}/{component}.js').read()
    outline = source.split('var Outline = ')[1].split('var TwoTone = ')[0]
    paths = ''.join(f'<path d="{d}" fill="#000"/>' for d in re.findall(r'd: "(.*?)"', outline))
    path = f'{out_dir}/{component}.svg'
    with open(path, 'w') as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">{paths}</svg>')
    return path


def swiftdraw(*args):
    subprocess.run(['swiftdraw', *args, '--quiet'], check=True)


def main(esm_dir):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with tempfile.TemporaryDirectory() as svgs:
        for key, component in TOOLBAR_ICONS.items():
            svg = outline_svg(esm_dir, component, svgs)
            for scale, suffix in (('1x', ''), ('2x', '@2x'), ('3x', '@3x')):
                swiftdraw(svg, '--format', 'png', '--size', TOOLBAR_POINTS, '--scale', scale,
                          '--output', f'{root}/assets/icons/iconsax-{key}{suffix}.png')
        for key, component in SYMBOLS.items():
            name = f'iconsax-{key}'
            folder = f'{root}/assets/symbols/{name}.symbolset'
            os.makedirs(folder, exist_ok=True)
            swiftdraw(outline_svg(esm_dir, component, svgs), '--format', 'sfsymbol', '--insets', SYMBOL_INSETS,
                      '--output', f'{folder}/{name}.svg')
            with open(f'{folder}/Contents.json', 'w') as f:
                json.dump({'info': {'author': 'xcode', 'version': 1},
                           'symbols': [{'filename': f'{name}.svg', 'idiom': 'universal'}]}, f, indent=2)
                f.write('\n')


main(sys.argv[1])
