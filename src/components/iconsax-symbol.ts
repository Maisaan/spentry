// Custom SF Symbols in assets/symbols, added to the asset catalog by plugins/with-iconsax-symbols.
export type IconsaxSymbol = 'add-circle' | 'arrow-down' | 'check' | 'document-copy' | 'export-square' | 'scan';

export function iconsaxAssetName(symbol: IconsaxSymbol): string {
  return `iconsax-${symbol}`;
}
