using System;

namespace test1
{
    public partial class HorizontalBattery : Avalonia.Controls.UserControl
    {
        // 中心文本自动轮播开关（百分比/温度）
        public static readonly StyledProperty<bool> AutoRotateCenterProperty =
            AvaloniaProperty.Register<HorizontalBattery, bool>(nameof(AutoRotateCenter), true);

        // 轮播间隔（秒）
        public static readonly StyledProperty<int> RotateIntervalSecondsProperty =
            AvaloniaProperty.Register<HorizontalBattery, int>(nameof(RotateIntervalSeconds), 5);

        private DispatcherTimer? _centerRotateTimer;
        // 可选：宽度变化是否平滑动画
        public static readonly StyledProperty<bool> UseSmoothAnimationProperty =
            AvaloniaProperty.Register<HorizontalBattery, bool>(nameof(UseSmoothAnimation), true);

        // 低电量临界阈值（0-1）
        public static readonly StyledProperty<double> CriticalThresholdProperty =
            AvaloniaProperty.Register<HorizontalBattery, double>(nameof(CriticalThreshold), 0.15);

        // 在低电量时是否闪烁
        public static readonly StyledProperty<bool> IsBlinkOnCriticalProperty =
            AvaloniaProperty.Register<HorizontalBattery, bool>(nameof(IsBlinkOnCritical), true);

        // 是否处于充电状态（用于显示高亮流动）
        public static readonly StyledProperty<bool> IsChargingProperty =
            AvaloniaProperty.Register<HorizontalBattery, bool>(nameof(IsCharging), false);

        // 依赖属性：温度文本（例如 "37.8 °C"），在电池中央与百分比一起显示
        public static readonly StyledProperty<string> TemperatureTextProperty =
            AvaloniaProperty.Register<HorizontalBattery, string>(nameof(TemperatureText), "--");

        // 是否在中心显示温度（true 显示温度；false 显示电量百分比）
        public static readonly StyledProperty<bool> CenterShowsTemperatureProperty =
            AvaloniaProperty.Register<HorizontalBattery, bool>(nameof(CenterShowsTemperature), false);

        // 依赖属性：当前电量值
        public static readonly StyledProperty<double> ValueProperty =
            AvaloniaProperty.Register<HorizontalBattery, double>(nameof(Value), 0.0);

        // 依赖属性：最大电量
        public static readonly StyledProperty<double> MaximumProperty =
            AvaloniaProperty.Register<HorizontalBattery, double>(nameof(Maximum), 100.0);

        public double Value
        {
            get => GetValue(ValueProperty);
            set => SetValue(ValueProperty, value);
        }

        public double Maximum
        {
            get => GetValue(MaximumProperty);
            set => SetValue(MaximumProperty, value);
        }

        public bool UseSmoothAnimation
        {
            get => GetValue(UseSmoothAnimationProperty);
            set => SetValue(UseSmoothAnimationProperty, value);
        }

        public double CriticalThreshold
        {
            get => GetValue(CriticalThresholdProperty);
            set => SetValue(CriticalThresholdProperty, value);
        }

        public bool IsBlinkOnCritical
        {
            get => GetValue(IsBlinkOnCriticalProperty);
            set => SetValue(IsBlinkOnCriticalProperty, value);
        }

        public bool IsCharging
        {
            get => GetValue(IsChargingProperty);
            set => SetValue(IsChargingProperty, value);
        }

        public string TemperatureText
        {
            get => GetValue(TemperatureTextProperty);
            set => SetValue(TemperatureTextProperty, value);
        }

        public bool CenterShowsTemperature
        {
            get => GetValue(CenterShowsTemperatureProperty);
            set => SetValue(CenterShowsTemperatureProperty, value);
        }

        public bool AutoRotateCenter
        {
            get => GetValue(AutoRotateCenterProperty);
            set => SetValue(AutoRotateCenterProperty, value);
        }

        public int RotateIntervalSeconds
        {
            get => GetValue(RotateIntervalSecondsProperty);
            set => SetValue(RotateIntervalSecondsProperty, value);
        }

        public HorizontalBattery()
        {
            InitializeComponent();
            Loaded += OnLoaded;
            Unloaded += OnUnloaded;
            SizeChanged += OnSizeChanged;
        }

        private void OnLoaded(object? sender, RoutedEventArgs e)
        {
            UpdateBatteryDisplay();
            SetupCenterRotateTimer();
        }

        private void OnUnloaded(object? sender, RoutedEventArgs e)
        {
            _centerRotateTimer?.Stop();
            _centerRotateTimer = null;
            _widthTween.Stop();
            _blinkTween.Stop();
            _chargeTween.Stop();
            _blinking = _chargingShown = false;
        }

        private void OnSizeChanged(object? sender, SizeChangedEventArgs e)
        {
            UpdateBatteryDisplay();
        }

        protected override void OnPropertyChanged(AvaloniaPropertyChangedEventArgs change)
        {
            base.OnPropertyChanged(change);
            if (PercentageText == null)
                return; // still constructing

            if (change.Property == ValueProperty || change.Property == MaximumProperty)
                UpdateBatteryDisplay();
            else if (change.Property == IsChargingProperty)
                UpdateChargingVisual(IsCharging);
            else if (change.Property == TemperatureTextProperty || change.Property == CenterShowsTemperatureProperty)
                UpdateCenterText();
            else if (change.Property == AutoRotateCenterProperty || change.Property == RotateIntervalSecondsProperty)
                SetupCenterRotateTimer();
        }

        private readonly Tween _widthTween = new();
        private readonly Tween _blinkTween = new();
        private readonly Tween _chargeTween = new();
        private bool _blinking;
        private bool _chargingShown;

        private void UpdateBatteryDisplay()
        {
            if (Maximum <= 0) return;

            double percentage = Math.Clamp(Value / Maximum, 0.0, 1.0);

            // 更新电量填充宽度（减去边距与边框）
            double maxFillWidth = Math.Max(0, BatteryOutline.Bounds.Width - 8);
            double targetWidth = maxFillWidth * percentage;
            if (UseSmoothAnimation)
            {
                double current = double.IsNaN(ChargeLevelFill.Width) ? 0 : ChargeLevelFill.Width;
                _widthTween.Start(current, targetWidth, TimeSpan.FromMilliseconds(250), w => ChargeLevelFill.Width = w, easeOut: true);
            }
            else
            {
                _widthTween.Stop();
                ChargeLevelFill.Width = targetWidth;
            }

            // 根据电量百分比更新填充颜色：<10% 红，10%-20% 黄，>20% #FFB876DD
            if (percentage < 0.10)
                ChargeLevelFill.Fill = new SolidColorBrush(Colors.Red);
            else if (percentage < 0.20)
                ChargeLevelFill.Fill = new SolidColorBrush(Colors.Yellow);
            else
                ChargeLevelFill.Fill = new SolidColorBrush((Avalonia.Media.Color)WpfCompat.ColorConverter.ConvertFromString("#FFB876DD"));

            // 更新中央信息文本（百分比 + 温度）
            UpdateCenterText(percentage);

            // 低电量闪烁控制
            bool shouldBlink = IsBlinkOnCritical && percentage <= CriticalThreshold;
            if (shouldBlink != _blinking)
            {
                _blinking = shouldBlink;
                if (shouldBlink)
                {
                    _blinkTween.Start(1, 0.35, TimeSpan.FromSeconds(0.6), o => ChargeLevelFill.Opacity = o, repeat: true, autoReverse: true);
                }
                else
                {
                    _blinkTween.Stop();
                    ChargeLevelFill.Opacity = 1.0;
                }
            }

            // 充电效果可视性与动画控制（百分比100%时可隐藏）
            UpdateChargingVisual(IsCharging && percentage < 1.0);
        }

        private void UpdateCenterText(double? percentageOverride = null)
        {
            double percentage = percentageOverride ?? (Maximum > 0 ? Math.Clamp(Value / Maximum, 0.0, 1.0) : 0.0);
            if (PercentageText != null)
            {
                var percentText = string.Format("{0:P0}", percentage);
                var tempText = string.IsNullOrWhiteSpace(TemperatureText) ? "--" : TemperatureText;
                PercentageText.Text = CenterShowsTemperature ? tempText : percentText;
            }
        }

        private void UpdateChargingVisual(bool active)
        {
            ChargingOverlay.IsVisible = active;
            if (active == _chargingShown)
                return;
            _chargingShown = active;
            if (!active)
            {
                _chargeTween.Stop();
                return;
            }
            var stops = ((LinearGradientBrush)ChargingOverlay.Fill!).GradientStops;
            _chargeTween.Start(0, 1, TimeSpan.FromSeconds(2), offset =>
            {
                for (int i = 0; i < stops.Count; i++)
                    stops[i].Offset = offset + i * 0.2;
            }, repeat: true);
        }

        private void SetupCenterRotateTimer()
        {
            _centerRotateTimer?.Stop();

            if (!AutoRotateCenter)
            {
                _centerRotateTimer = null;
                return;
            }

            int secs = Math.Max(1, RotateIntervalSeconds);
            _centerRotateTimer ??= new DispatcherTimer();
            _centerRotateTimer.Interval = TimeSpan.FromSeconds(secs);
            _centerRotateTimer.Tick -= OnCenterRotateTick;
            _centerRotateTimer.Tick += OnCenterRotateTick;
            _centerRotateTimer.Start();
        }

        private void OnCenterRotateTick(object? sender, EventArgs e)
        {
            CenterShowsTemperature = !CenterShowsTemperature;
        }
    }
}