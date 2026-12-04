import { requireNativeModule } from 'expo';

import type { RecognizedLine } from '@/slips/parse-transfer-slip';

type TextRecognition = {
  recognizeText(imageDataUri: string): Promise<RecognizedLine[]>;
};

export function recognizeText(imageDataUri: string): Promise<RecognizedLine[]> {
  return requireNativeModule<TextRecognition>('TextRecognition').recognizeText(imageDataUri);
}
