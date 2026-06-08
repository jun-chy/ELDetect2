// LabelPositionUtils.ets

import { DetectionBox } from '../util/DetectionTypes'

export const OFFSET_RATIO: number = 0.3

export interface Point {
  x: number
  y: number
}

export interface RectBox {
  x1: number
  y1: number
  x2: number
  y2: number
}

export interface OffsetDetail {
  xOffsetAbs: number
  yOffsetAbs: number
  xOffsetRatio: number
  yOffsetRatio: number
}

export interface LabelPositionCheckResult {
  ok: boolean
  detail: OffsetDetail | null
  message: string
  allowedArea: RectBox | null
}


export function toRectBox(box: DetectionBox): RectBox {
  return {
    x1: box.x1,
    y1: box.y1,
    x2: box.x2,
    y2: box.y2
  }
}

export function getBoxCenter(box: RectBox): Point {
  return {
    x: (box.x1 + box.x2) / 2,
    y: (box.y1 + box.y2) / 2
  }
}

export function isPointInBox(point: Point, box: RectBox): boolean {
  return point.x >= box.x1 &&
    point.x <= box.x2 &&
    point.y >= box.y1 &&
    point.y <= box.y2
}

export function isBoxInside(innerBox: RectBox, outerBox: RectBox): boolean {
  return innerBox.x1 >= outerBox.x1 &&
    innerBox.y1 >= outerBox.y1 &&
    innerBox.x2 <= outerBox.x2 &&
    innerBox.y2 <= outerBox.y2
}

export function getAllowedOffsetArea(packageBox: RectBox): RectBox {
  const packageCenter = getBoxCenter(packageBox)
  const packageW = packageBox.x2 - packageBox.x1
  const packageH = packageBox.y2 - packageBox.y1

  const offsetW = packageW * OFFSET_RATIO
  const offsetH = packageH * OFFSET_RATIO

  let offsetX1 = packageCenter.x - offsetW / 2
  let offsetY1 = packageCenter.y - offsetH / 2
  let offsetX2 = packageCenter.x + offsetW / 2
  let offsetY2 = packageCenter.y + offsetH / 2

  offsetX1 = Math.max(offsetX1, packageBox.x1)
  offsetY1 = Math.max(offsetY1, packageBox.y1)
  offsetX2 = Math.min(offsetX2, packageBox.x2)
  offsetY2 = Math.min(offsetY2, packageBox.y2)

  return {
    x1: offsetX1,
    y1: offsetY1,
    x2: offsetX2,
    y2: offsetY2
  }
}

function roundTo(value: number, digits: number = 2): number {
  const factor = Math.pow(10, digits)
  return Math.round(value * factor) / factor
}

export function checkLabelPosition(
  packageBox: DetectionBox | null,
  labelBox: DetectionBox | null
): LabelPositionCheckResult {
  if (!packageBox || !labelBox) {
    return {
      ok: false,
      detail: null,
      message: '缺失纸盒/标签，无法判定',
      allowedArea: null
    }
  }

  const packageRect = toRectBox(packageBox)
  const labelRect = toRectBox(labelBox)

  const packageCenter = getBoxCenter(packageRect)
  const labelCenter = getBoxCenter(labelRect)

  const allowedArea = getAllowedOffsetArea(packageRect)

  const centerInAllowed = isPointInBox(labelCenter, allowedArea)
  if (!centerInAllowed) {
    return {
      ok: false,
      detail: null,
      message: '位置偏差,标签形心超出合理偏差区域',
      allowedArea
    }
  }

  const labelInPackage = isBoxInside(labelRect, packageRect)
  if (!labelInPackage) {
    return {
      ok: false,
      detail: null,
      message: '位置偏差,标签超出纸盒边界',
      allowedArea
    }
  }

  const packageW = packageRect.x2 - packageRect.x1
  const packageH = packageRect.y2 - packageRect.y1

  const xOffsetAbs = Math.abs(labelCenter.x - packageCenter.x)
  const yOffsetAbs = Math.abs(labelCenter.y - packageCenter.y)

  const xOffsetRatio = roundTo((xOffsetAbs / packageW) * 100, 2)
  const yOffsetRatio = roundTo((yOffsetAbs / packageH) * 100, 2)

  return {
    ok: true,
    detail: {
      xOffsetAbs: roundTo(xOffsetAbs, 2),
      yOffsetAbs: roundTo(yOffsetAbs, 2),
      xOffsetRatio,
      yOffsetRatio
    },
    message: `位置合规（水平偏移${xOffsetRatio}% / 垂直偏移${yOffsetRatio}%）`,
    allowedArea
  }
}

