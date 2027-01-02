import { curves } from '@kit.ArkUI';

/**
 * 轻题鸿蒙版统一动效规范。
 * 时长与曲线取自 HarmonyOS Design 动效属性及 ArkUI 动画建议：
 * - 100ms：颜色等简单状态变化；150ms：小范围反馈；200ms：局部转场；300ms：页签/全屏过渡
 * - 标准曲线用于视线内状态变化，减速曲线用于入场，加速曲线用于出场，页面层级转场使用弹性曲线
 */
export class MotionDuration {
  static readonly micro: number = 100;
  static readonly short: number = 150;
  static readonly medium: number = 200;
  static readonly page: number = 300;
}

export class MotionCurve {
  static readonly standard: Curve = Curve.FastOutSlowIn;
  static readonly enter: Curve = Curve.LinearOutSlowIn;
  static readonly exit: Curve = Curve.FastOutLinearIn;
  static readonly page: ICurve = curves.springMotion();
}

export class MotionPress {
  static readonly light: ClickEffect = { level: ClickEffectLevel.LIGHT };
  static readonly middle: ClickEffect = { level: ClickEffectLevel.MIDDLE };
}

export class Motion {
  /** 页面层级转场：前进从右侧滑入、返回从左侧滑入；旧页反向轻移淡出。 */
  static pageSwitch(forward: boolean): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ x: forward ? 32 : -32, y: 0 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.page, curve: MotionCurve.page }),
      TransitionEffect.translate({ x: forward ? -16 : 16, y: 0 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.page, curve: MotionCurve.page })
    );
  }

  /** 练习、背题与模拟考试的题卡切换。 */
  static questionSwitch(forward: boolean): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ x: forward ? 24 : -24, y: 0 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.medium, curve: MotionCurve.enter }),
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.short, curve: MotionCurve.exit })
    );
  }

  /** 自定义弹窗与浮层的遮罩。 */
  static dialogScrim(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.medium, curve: MotionCurve.enter }),
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.short, curve: MotionCurve.exit })
    );
  }

  /** 自定义弹窗与浮层的卡片：淡入 + 轻微放大，退出淡出并轻微缩小。 */
  static dialogCard(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.scale({ x: 0.96, y: 0.96 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.medium, curve: MotionCurve.enter }),
      TransitionEffect.scale({ x: 0.98, y: 0.98 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.short, curve: MotionCurve.exit })
    );
  }

  /** 仅需淡入淡出的全屏遮罩（如忙碌加载）。 */
  static overlayFade(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.medium, curve: MotionCurve.enter }),
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.short, curve: MotionCurve.exit })
    );
  }

  /** 条件显示区域：淡入并轻微上移；退出淡出。 */
  static reveal(): TransitionEffect {
    return TransitionEffect.asymmetric(
      TransitionEffect.translate({ x: 0, y: 8 })
        .combine(TransitionEffect.OPACITY)
        .animation({ duration: MotionDuration.medium, curve: MotionCurve.enter }),
      TransitionEffect.OPACITY.animation({ duration: MotionDuration.short, curve: MotionCurve.exit })
    );
  }

  /** 同页签内分段内容（目录 / 答题卡）切换。 */
  static panelSwitch(): TransitionEffect {
    return TransitionEffect.OPACITY.animation({ duration: MotionDuration.short, curve: MotionCurve.standard });
  }
}
