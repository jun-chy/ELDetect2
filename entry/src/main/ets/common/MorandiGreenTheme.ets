export class MorandiGreenTheme {
  static readonly white: string = '#FFFFFF'

  // 背景层
  static readonly bgLayer1: string = '#F6FBF8'
  static readonly bgLayer2: string = '#F1FAF5'
  static readonly bgLayer3: string = '#F3F8F5'
  static readonly bgHighlight: string = '#F1FAF5'

  // 品牌与强调
  static readonly brandPrimary: string = '#125543'
  static readonly brandPrimaryDeep: string = '#154F3E'
  static readonly success: string = '#1C9767'
  static readonly warning: string = '#A5744F'
  static readonly danger: string = '#AA5F68'

  // 文本层
  static readonly textPrimary: string = '#4F6F61'
  static readonly textSecondary: string = '#6D8A7B'
  static readonly textMuted: string = '#70897C'
  static readonly textOnBrand: string = '#FFFFFF'

  // 表面层
  static readonly softGlow: string = 'rgba(255,255,255,0.96)'
  static readonly surfaceCard: string = '#FFFFFF'
  static readonly surfaceCardBorder: string = '#6B8C78'
  static readonly surfaceTag: string = '#F3F8F5'
  static readonly divider: string = '#F3F8F5'

  // 阴影/遮罩
  static readonly shadowSoft: string = 'rgba(0,0,0,0)'
  static readonly maskStart: string = 'rgba(0,0,0,0)'
  static readonly maskEnd: string = 'rgba(0,0,0,0)'

  // 兼容别名
  static readonly bgGray1: string = MorandiGreenTheme.bgLayer1
  static readonly bgGray2: string = MorandiGreenTheme.bgLayer3
  static readonly accentSoft1: string = '#6B8C78'
  static readonly accentSoft2: string = '#6D8A7B'
  static readonly accentSoft3: string = '#70897C'
  static readonly greenPrimary: string = MorandiGreenTheme.success
  static readonly greenDark: string = MorandiGreenTheme.brandPrimaryDeep
  static readonly greenDeep: string = MorandiGreenTheme.brandPrimary
}
