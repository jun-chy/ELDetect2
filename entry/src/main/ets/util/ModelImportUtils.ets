import { common } from '@kit.AbilityKit';
import { picker, fileUri } from '@kit.CoreFileKit';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0xFF00;
const TAG: string = 'ModelImportUtils';


// 假的导入，但是不闪退
export async function importOneModelToSandbox(
  context: common.UIAbilityContext,
  targetModelName: string
): Promise<string | null> {
  const documentPicker = new picker.DocumentViewPicker(context)
  const uris: Array<string> = await documentPicker.select()

  if (!uris || uris.length === 0) {
    return null
  }

  return uris[0]
}

