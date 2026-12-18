using System.Diagnostics;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Ellipse = System.Windows.Shapes.Ellipse;
using Rectangle = System.Windows.Shapes.Rectangle;
using System.Windows.Threading;
using Microsoft.Win32;

namespace LittleLiving;

public partial class MainWindow : Window
{
    private const double ArtWidth = 2048;
    private const double ArtHeight = 1360;
    private readonly string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
    private readonly string statePath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "LittleLiving", "room.json");
    private readonly List<RoomItem> items = [];
    private readonly List<string> musicFiles = [];
    private readonly MediaPlayer player = new();
    private readonly Dictionary<string, BitmapImage> imageCache = new(StringComparer.OrdinalIgnoreCase);
    private readonly Dictionary<string, System.Media.SoundPlayer> sounds = new(StringComparer.OrdinalIgnoreCase);
    private readonly Random random = new();
    private readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(1) };
    private readonly DispatcherTimer animation = new() { Interval = TimeSpan.FromMilliseconds(40) };
    private readonly List<(Ellipse Flake, double Speed)> snowflakes = [];
    private readonly List<(Ellipse Mark, long ExpiresAt)> frostMarks = [];
    private Image? fireImage;
    private Image? catTail;
    private double tailAngle;
    private Image roomArt = new();
    private TextBlock? clockLabel;
    private string? draggingPath;
    private string? resizingPath;
    private string? draggingProp;
    private Point propStart;
    private Image? propImage;
    private Vector propOffset;
    private bool propMoved;
    private Vector dragOffset;
    private Point resizeStart;
    private double resizeStartWidth;
    private double resizeStartHeight;
    private bool lampOn = true;
    private bool fireOn;
    private bool teaReady;
    private bool teaBagAdded;
    private bool matchLit;
    private bool drawingWindow;
    private bool localPlaying;
    private bool netEaseSelected;
    private bool updatingPlaylist;
    private readonly System.Windows.Forms.NotifyIcon tray = new();
    private DateTime lastCatClick = DateTime.MinValue;

    public MainWindow()
    {
        InitializeComponent();
        LoadState();
        SetupTray();
        Closed += (_, _) => { tray.Visible = false; tray.Dispose(); };
        Loaded += (_, _) => { RenderRoom(); clock.Start(); };
        SizeChanged += (_, _) => RenderRoom();
        clock.Tick += (_, _) =>
        {
            if (clockLabel is not null) clockLabel.Text = DateTime.Now.ToString("HH:mm");
            if (MusicCard.Visibility == Visibility.Visible) UpdateNowPlaying();
        };
        animation.Tick += (_, _) => AnimateRoom();
        Loaded += (_, _) => animation.Start();
        player.MediaEnded += (_, _) => { player.Position = TimeSpan.Zero; player.Play(); };
        player.MediaFailed += (_, _) => ShowToast("无法播放此音频格式");
    }

    private double Scale => Math.Max(ActualWidth / ArtWidth, ActualHeight / ArtHeight);
    private double OffsetX => (ActualWidth - ArtWidth * Scale) / 2;
    private double OffsetY => (ActualHeight - ArtHeight * Scale) / 2;
    private Point ArtPoint(Point p) => new((p.X - OffsetX) / Scale, (p.Y - OffsetY) / Scale);
    private Rect ArtRect(double x, double y, double w, double h) => new(OffsetX + x * Scale, OffsetY + y * Scale, w * Scale, h * Scale);
    private string Asset(string relative) => Path.Combine(AppContext.BaseDirectory, "Assets", relative.Replace('/', Path.DirectorySeparatorChar));

    private BitmapImage? LoadImage(string relative)
    {
        if (imageCache.TryGetValue(relative, out var cached)) return cached;
        var path = Asset(relative);
        if (!File.Exists(path)) return null;
        var image = new BitmapImage();
        image.BeginInit(); image.UriSource = new Uri(path); image.CacheOption = BitmapCacheOption.OnLoad; image.EndInit(); image.Freeze();
        imageCache[relative] = image;
        return image;
    }

    private void RenderRoom()
    {
        if (!IsLoaded || ActualWidth <= 0 || ActualHeight <= 0) return;
        Room.Children.Clear();
        snowflakes.Clear();
        frostMarks.Clear();
        roomArt = AddImage("Room/living-room.png", new Rect(OffsetX, OffsetY, ArtWidth * Scale, ArtHeight * Scale));
        if (roomArt.Source is null) Room.Background = new SolidColorBrush(Color.FromRgb(55, 45, 37));
        if (!lampOn) Room.Children.Add(new Rectangle { Width = ActualWidth, Height = ActualHeight, Fill = new SolidColorBrush(Color.FromArgb(90, 12, 20, 48)), IsHitTestVisible = false });
        else
        {
            var glow = new Ellipse { Width = 420 * Scale, Height = 500 * Scale, IsHitTestVisible = false,
                Fill = new RadialGradientBrush(Color.FromArgb(54, 255, 213, 132), Color.FromArgb(0, 255, 213, 132)) };
            Canvas.SetLeft(glow, OffsetX + 1100 * Scale); Canvas.SetTop(glow, OffsetY + 390 * Scale); Room.Children.Add(glow);
        }
        if (lampOn) AddImage("Effects/lamp-on.png", ArtRect(1280, 450, 190, 300));
        if (matchLit) AddImage("Effects/fire.png", ArtRect(1495, 700, 55, 55));
        if (fireOn)
        {
            var fireGlow = new Ellipse { Width = 400 * Scale, Height = 320 * Scale, IsHitTestVisible = false,
                Fill = new RadialGradientBrush(Color.FromArgb(75, 255, 100, 28), Color.FromArgb(0, 255, 100, 28)) };
            Canvas.SetLeft(fireGlow, OffsetX + 1590 * Scale); Canvas.SetTop(fireGlow, OffsetY + 610 * Scale); Room.Children.Add(fireGlow);
            fireImage = AddImage("Effects/fire.png", ArtRect(1715, 705, 125, 150));
        }
        if (teaBagAdded) AddImage("Effects/tea-bag.png", ArtRect(990, 855, 38, 44));
        else AddImage("Effects/tea-bag.png", ArtRect(994, 950, 34, 40));
        AddImage("Effects/tea-kettle.png", ArtRect(1150, 854, 100, 120));
        AddImage("Effects/matches.png", ArtRect(1500, 700, 64, 55));
        AddImage("Effects/trash-bin.png", ArtRect(1360, 895, 140, 200));
        catTail = AddImage("Effects/cat-tail.png", ArtRect(700, 685, 240, 160));
        AddImage("Effects/cat-body.png", ArtRect(700, 685, 240, 160));
        for (var i = 0; i < 30; i++)
        {
            var size = (i % 3 + 2) * Scale;
            var dot = new Ellipse { Width = size, Height = size,
                Fill = new SolidColorBrush(Color.FromArgb(150, 244, 248, 255)), IsHitTestVisible = false };
            Canvas.SetLeft(dot, OffsetX + (700 + random.Next(530)) * Scale);
            Canvas.SetTop(dot, OffsetY + (65 + random.Next(495)) * Scale);
            Room.Children.Add(dot);
            snowflakes.Add((dot, (0.35 + random.NextDouble() * 0.8) * Scale));
        }
        AddImage("Effects/window-foreground.png", ArtRect(700, 65, 530, 495));
        clockLabel = AddText(DateTime.Now.ToString("HH:mm"), ArtRect(1340, 108, 230, 38), 29, Color.FromRgb(244, 229, 201));

        var shelf = items.Where(x => x.Kind == "shelf").Take(10).ToList();
        var slots = new[] { (250d, 226d, 388d, 4), (410d, 388d, 130d, 2), (250d, 543d, 285d, 4) };
        var shelfIndex = 0;
        foreach (var section in slots)
        {
            for (var i = 0; i < section.Item4 && shelfIndex < shelf.Count; i++, shelfIndex++)
            {
                var item = shelf[shelfIndex]; var x = section.Item1 + i * section.Item3 / section.Item4;
                var imagePath = Directory.Exists(item.Path) ? "Storage/storage-box.png" : $"Books/book-{(shelfIndex % 8) + 1:00}.png";
                AddItemVisual(item, imagePath, ArtRect(x + 3, section.Item2 - 130, section.Item3 / section.Item4 - 6, 130));
            }
        }

        var photos = items.Where(x => x.Kind == "photo").Take(6).ToList();
        for (var i = 0; i < photos.Count; i++)
        {
            var item = photos[i];
            var slot = item.Width > 0 && item.Height > 0
                ? ArtRect(item.X, item.Y, item.Width, item.Height)
                : ArtRect(1315 + i % 3 * 90, 210 + i / 3 * 120, 80, 110);
            AddItemVisual(item, $"Frames/frame-{(i % 3) + 1:00}.png", slot, true);
        }
        var displayed = items.Select(x => x.Path).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var desktopEntries = SafeDesktopEntries().Where(p => !displayed.Contains(p)).Take(30).ToList();
        for (var i = 0; i < desktopEntries.Count; i++)
        {
            var x = ActualWidth - 112 - (i / 8) * 100;
            var y = 80 + (i % 8) * 98;
            AddDesktopFile(desktopEntries[i], new Rect(x, y, 92, 88));
        }
    }

    private Image AddImage(string asset, Rect rect)
    {
        var image = new Image { Source = LoadImage(asset), Width = rect.Width, Height = rect.Height, Stretch = Stretch.Uniform, IsHitTestVisible = false };
        Canvas.SetLeft(image, rect.X); Canvas.SetTop(image, rect.Y); Room.Children.Add(image); return image;
    }

    private void AnimateRoom()
    {
        foreach (var (flake, speed) in snowflakes)
        {
            var top = Canvas.GetTop(flake) + speed;
            Canvas.SetTop(flake, top > OffsetY + 560 * Scale ? OffsetY + 65 * Scale : top);
        }
        for (var index = frostMarks.Count - 1; index >= 0; index--)
        {
            var (mark, expiresAt) = frostMarks[index];
            var remaining = expiresAt - Environment.TickCount64;
            if (remaining <= 0) { Room.Children.Remove(mark); frostMarks.RemoveAt(index); }
            else mark.Opacity = 0.55 * Math.Min(1, remaining / 1800.0);
        }
        tailAngle = Math.Sin(Environment.TickCount64 / 390.0) * 5;
        if (catTail is not null)
        {
            catTail.RenderTransformOrigin = new Point(.56, .76);
            catTail.RenderTransform = new RotateTransform(tailAngle);
        }
        if (fireImage is not null) fireImage.Opacity = 0.83 + (Math.Sin(Environment.TickCount64 / 150.0) + 1) * 0.08;
    }

    private TextBlock AddText(string value, Rect rect, double size, Color color)
    {
        var text = new TextBlock { Text = value, FontSize = size * Scale, Foreground = new SolidColorBrush(color), FontWeight = FontWeights.SemiBold,
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
        text.Width = rect.Width; text.TextAlignment = TextAlignment.Center; Canvas.SetLeft(text, rect.X); Canvas.SetTop(text, rect.Y); Room.Children.Add(text); return text;
    }

    private void AddItemVisual(RoomItem item, string asset, Rect rect, bool photo = false)
    {
        var holder = new Grid { Width = rect.Width, Height = rect.Height, Tag = item, Cursor = Cursors.Hand, Background = Brushes.Transparent };
        if (photo && File.Exists(item.Path))
        {
            var picture = new Image { Source = LoadFileImage(item.Path), Stretch = Stretch.UniformToFill, Margin = new Thickness(rect.Width * .14, rect.Height * .17, rect.Width * .14, rect.Height * .23) };
            holder.Children.Add(picture);
        }
        var frame = LoadImage(asset);
        if (frame is not null) holder.Children.Add(new Image { Source = frame, Stretch = Stretch.Fill, IsHitTestVisible = false });
        if (photo) holder.Children.Add(new Border { Width = 12 * Scale, Height = 12 * Scale, HorizontalAlignment = HorizontalAlignment.Right,
            VerticalAlignment = VerticalAlignment.Bottom, Background = new SolidColorBrush(Color.FromRgb(76, 125, 198)),
            BorderBrush = Brushes.White, BorderThickness = new Thickness(1), IsHitTestVisible = false });
        holder.MouseLeftButtonDown += Item_MouseLeftButtonDown; holder.MouseMove += Item_MouseMove; holder.MouseLeftButtonUp += Item_MouseLeftButtonUp;
        holder.MouseRightButtonUp += Item_MouseRightButtonUp;
        Canvas.SetLeft(holder, rect.X); Canvas.SetTop(holder, rect.Y); Panel.SetZIndex(holder, 5); Room.Children.Add(holder);
    }

    private void AddDesktopFile(string path, Rect rect)
    {
        var panel = new StackPanel { Width = rect.Width, Height = rect.Height, Tag = new RoomItem { Path = path, Kind = "desktop" }, Cursor = Cursors.Hand, Background = Brushes.Transparent };
        var icon = new Image { Source = Directory.Exists(path) ? null : LoadFileImage(path), Width = 42, Height = 42, Stretch = Stretch.Uniform, HorizontalAlignment = HorizontalAlignment.Center };
        if (Directory.Exists(path)) icon.Source = LoadImage("Storage/storage-box.png");
        panel.Children.Add(icon);
        panel.Children.Add(new TextBlock { Text = Path.GetFileName(path), Foreground = Brushes.White, FontSize = 11, TextAlignment = TextAlignment.Center, TextWrapping = TextWrapping.Wrap, MaxHeight = 36 });
        panel.MouseLeftButtonDown += Item_MouseLeftButtonDown; panel.MouseMove += Item_MouseMove; panel.MouseLeftButtonUp += Item_MouseLeftButtonUp;
        panel.MouseRightButtonUp += Item_MouseRightButtonUp;
        Canvas.SetLeft(panel, rect.X); Canvas.SetTop(panel, rect.Y); Panel.SetZIndex(panel, 6); Room.Children.Add(panel);
    }

    private BitmapImage? LoadFileImage(string path)
    {
        try { if (!File.Exists(path)) return null; var bitmap = new BitmapImage(); bitmap.BeginInit(); bitmap.UriSource = new Uri(path); bitmap.DecodePixelWidth = 320; bitmap.CacheOption = BitmapCacheOption.OnLoad; bitmap.EndInit(); bitmap.Freeze(); return bitmap; }
        catch { return null; }
    }

    private IEnumerable<string> SafeDesktopEntries()
    {
        try { return Directory.EnumerateFileSystemEntries(desktop).OrderBy(Path.GetFileName).ToList(); }
        catch { return []; }
    }

    private void Item_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (sender is not FrameworkElement element || element.Tag is not RoomItem item) return;
        if (e.ClickCount == 2) { OpenPath(item.Path); return; }
        if (item.Kind == "photo" && element is Grid frame &&
            e.GetPosition(element).X > frame.ActualWidth - 16 && e.GetPosition(element).Y > frame.ActualHeight - 16)
        {
            if (item.Width <= 0 || item.Height <= 0)
            {
                item.Width = frame.ActualWidth / Scale;
                item.Height = frame.ActualHeight / Scale;
                var topLeft = ArtPoint(new Point(Canvas.GetLeft(frame), Canvas.GetTop(frame)));
                item.X = topLeft.X;
                item.Y = topLeft.Y;
            }
            resizingPath = item.Path;
            resizeStart = e.GetPosition(Room);
            resizeStartWidth = item.Width;
            resizeStartHeight = item.Height;
            element.CaptureMouse();
            e.Handled = true;
            return;
        }
        draggingPath = item.Path; var p = e.GetPosition(Room); dragOffset = p - new Point(Canvas.GetLeft(element), Canvas.GetTop(element));
        element.CaptureMouse(); e.Handled = true;
    }
    private void Item_MouseMove(object sender, MouseEventArgs e)
    {
        if (resizingPath is not null && e.LeftButton == MouseButtonState.Pressed)
        {
            var item = items.FirstOrDefault(x => x.Path == resizingPath);
            if (item is not null)
            {
                var delta = e.GetPosition(Room).X - resizeStart.X;
                var ratio = resizeStartWidth / Math.Max(resizeStartHeight, 1);
                var maximumWidth = Math.Min(280, 280 * ratio);
                var width = Math.Clamp(resizeStartWidth + delta / Scale, Math.Min(44, maximumWidth), maximumWidth);
                item.Width = width;
                item.Height = Math.Min(width / ratio, 280);
                if (sender is FrameworkElement resizedElement) { resizedElement.Width = item.Width * Scale; resizedElement.Height = item.Height * Scale; }
            }
            return;
        }
        if (draggingPath is null || e.LeftButton != MouseButtonState.Pressed || sender is not FrameworkElement element) return;
        var p = e.GetPosition(Room); Canvas.SetLeft(element, p.X - dragOffset.X); Canvas.SetTop(element, p.Y - dragOffset.Y);
    }
    private void Item_MouseLeftButtonUp(object sender, MouseButtonEventArgs e)
    {
        if (resizingPath is not null)
        {
            if (sender is FrameworkElement resizeElement) resizeElement.ReleaseMouseCapture();
            resizingPath = null;
            SaveState(); RenderRoom();
            return;
        }
        if (draggingPath is null) return;
        if (sender is FrameworkElement element) element.ReleaseMouseCapture();
        var dropPoint = e.GetPosition(Room);
        var p = ArtPoint(dropPoint); var path = draggingPath; draggingPath = null;
        if (p.X > 1360 && p.X < 1515 && p.Y > 895 && p.Y < 1100) { Recycle(path); return; }
        var storageTarget = Room.Children.OfType<FrameworkElement>().FirstOrDefault(target =>
            !ReferenceEquals(target, sender) && target.Tag is RoomItem destination && Directory.Exists(destination.Path) &&
            new Rect(Canvas.GetLeft(target), Canvas.GetTop(target), target.ActualWidth, target.ActualHeight).Contains(dropPoint));
        if (storageTarget?.Tag is RoomItem folder && File.Exists(path)) { MoveIntoFolder(path, folder.Path); return; }
        var current = items.FirstOrDefault(x => x.Path.Equals(path, StringComparison.OrdinalIgnoreCase));
        if (current is not null)
        {
            if (p.X is > 240 and < 660 && p.Y is > 95 and < 660) current.Kind = "shelf";
            else if (p.X is > 1300 and < 1610 && p.Y is > 185 and < 500)
            {
                current.Kind = "photo";
                if (current.Width <= 0 || current.Height <= 0) { current.Width = 80; current.Height = 110; }
                if (sender is FrameworkElement photoElement)
                {
                    var topLeft = ArtPoint(new Point(Canvas.GetLeft(photoElement), Canvas.GetTop(photoElement)));
                    current.X = Math.Clamp(topLeft.X, 1305, 1595 - current.Width);
                    current.Y = Math.Clamp(topLeft.Y, 190, 480 - current.Height);
                }
            }
            else { items.Remove(current); }
        }
        else if (p.X is > 240 and < 660 && p.Y is > 95 and < 660) items.Add(new RoomItem { Path = path, Kind = "shelf" });
        else if (p.X is > 1300 and < 1610 && p.Y is > 185 and < 500 && IsPhoto(path))
        {
            var count = items.Count(x => x.Kind == "photo");
            items.Add(new RoomItem { Path = path, Kind = "photo", X = 1315 + count % 3 * 90, Y = 210 + count / 3 * 120, Width = 80, Height = 110 });
        }
        SaveState(); RenderRoom();
    }
    private void Item_MouseRightButtonUp(object sender, MouseButtonEventArgs e)
    {
        if (sender is FrameworkElement { Tag: RoomItem item })
        {
            var menu = new ContextMenu();
            menu.Items.Add(new MenuItem { Header = "打开", Command = new RelayCommand(() => OpenPath(item.Path)) });
            menu.Items.Add(new MenuItem { Header = "从房间移出", Command = new RelayCommand(() => { items.RemoveAll(x => x.Path == item.Path); SaveState(); RenderRoom(); }) });
            menu.IsOpen = true;
        }
    }

    private void Room_MouseLeftButtonDown(object sender, MouseButtonEventArgs e)
    {
        if (MusicCard.Visibility == Visibility.Visible)
        {
            MusicCard.Visibility = Visibility.Collapsed;
            return;
        }
        var p = ArtPoint(e.GetPosition(Room));
        if (new Rect(1500, 700, 64, 55).Contains(p)) { BeginPropDrag("matches", p, "Effects/matches.png", new Rect(1500, 700, 64, 55)); return; }
        if (new Rect(1150, 854, 100, 120).Contains(p)) { BeginPropDrag("kettle", p, "Effects/tea-kettle.png", new Rect(1150, 854, 100, 120)); return; }
        if (!teaBagAdded && new Rect(986, 942, 50, 56).Contains(p)) { BeginPropDrag("teaBag", p, "Effects/tea-bag.png", new Rect(994, 950, 34, 40)); return; }
        if (p.X > 1360 && p.X < 1515 && p.Y > 895 && p.Y < 1100) { ShowToast("把文件拖到废纸篓即可移入回收站"); return; }
        if (p.X is > 1280 and < 1470 && p.Y is > 450 and < 750) { lampOn = !lampOn; PlaySound(lampOn ? "lamp-on.wav" : "lamp-off.wav"); SaveState(); RenderRoom(); return; }
        if (p.X is > 1640 and < 1955 && p.Y is > 625 and < 915)
        {
            if (fireOn) { fireOn = false; PlaySound("fire-off.wav"); SaveState(); RenderRoom(); ShowToast("壁炉已熄灭"); }
            else if (matchLit) { fireOn = true; matchLit = false; PlaySound("fire-on.wav"); SaveState(); RenderRoom(); ShowToast("壁炉点燃了"); }
            else ShowToast("先点击闹钟旁的火柴");
            return;
        }
        if (p.X is > 80 and < 370 && p.Y is > 565 and < 790) { ToggleMusic_Click(this, new RoutedEventArgs()); return; }
        if (p.X is > 985 and < 1040 && p.Y is > 940 and < 1005) { teaBagAdded = true; PlaySound("tea-bag.wav"); RenderRoom(); ShowToast("把茶壶移到杯子旁倒水"); return; }
        if (p.X is > 700 and < 940 && p.Y is > 680 and < 850)
        {
            PlaySound("cat-meow.wav");
            if ((DateTime.Now - lastCatClick).TotalMilliseconds < 700) ShowToast("喵！");
            else ShowToast("小猫打了个哈欠");
            lastCatClick = DateTime.Now; return;
        }
        if (p.X is > 950 and < 1080 && p.Y is > 875 and < 970)
        {
            if (teaBagAdded) { teaReady = true; PlaySound("tea-ready.wav"); ShowToast("茶泡好了"); }
            else ShowToast("先把茶包放进杯子，再用茶壶倒水");
            RenderRoom(); return;
        }
        if (p.X is > 1150 and < 1250 && p.Y is > 850 and < 980 && teaBagAdded) { teaReady = true; PlaySound("tea-pour.wav"); ShowToast("茶泡好了"); return; }
        drawingWindow = p.X is > 700 and < 1230 && p.Y is > 65 and < 560;
        if (drawingWindow) Room.CaptureMouse();
    }

    private void Room_MouseMove(object sender, MouseEventArgs e)
    {
        if (draggingProp is not null && propImage is not null && e.LeftButton == MouseButtonState.Pressed)
        {
            var position = e.GetPosition(Room);
            var start = new Point(OffsetX + propStart.X * Scale, OffsetY + propStart.Y * Scale);
            propMoved |= (position - start).Length > 5;
            Canvas.SetLeft(propImage, position.X - propOffset.X);
            Canvas.SetTop(propImage, position.Y - propOffset.Y);
            return;
        }
        if (drawingWindow && e.LeftButton == MouseButtonState.Pressed)
        {
            var p = ArtPoint(e.GetPosition(Room));
            var mark = new Ellipse { Width = 24 * Scale, Height = 20 * Scale, Fill = new SolidColorBrush(Color.FromArgb(90, 235, 245, 250)), IsHitTestVisible = false };
            Canvas.SetLeft(mark, OffsetX + p.X * Scale - mark.Width / 2); Canvas.SetTop(mark, OffsetY + p.Y * Scale - mark.Height / 2); Panel.SetZIndex(mark, 8); Room.Children.Add(mark);
            frostMarks.Add((mark, Environment.TickCount64 + 13_000));
            return;
        }
        if (sender is FrameworkElement element && draggingPath is null && e.LeftButton == MouseButtonState.Released && e.RightButton == MouseButtonState.Released)
        {
            var p = ArtPoint(e.GetPosition(Room));
            if (p.X is > 700 and < 1230 && p.Y is > 65 and < 560) element.Cursor = Cursors.Pen;
            else element.Cursor = Cursors.Arrow;
        }
    }

    private void Room_MouseLeftButtonUp(object sender, MouseButtonEventArgs e)
    {
        if (draggingProp is not null)
        {
            var prop = draggingProp;
            var point = ArtPoint(e.GetPosition(Room));
            draggingProp = null;
            propImage = null;
            Room.ReleaseMouseCapture();
            if (prop == "matches" && propMoved && new Rect(1645, 625, 310, 290).Contains(point))
            {
                fireOn = true; PlaySound("match-strike.wav"); PlaySound("fire-on.wav"); SaveState(); ShowToast("壁炉已点燃");
            }
            else if (prop == "teaBag" && (!propMoved || new Rect(940, 865, 140, 110).Contains(point)))
            {
                teaBagAdded = true; teaReady = false; PlaySound("tea-bag.wav"); ShowToast("茶包放好了，把茶壶拖到杯子上");
            }
            else if (prop == "kettle" && (!propMoved || new Rect(940, 865, 140, 110).Contains(point)))
            {
                if (teaBagAdded) { teaReady = true; PlaySound("tea-pour.wav"); ShowToast("茶泡好了"); }
                else ShowToast("先把茶包放进杯子");
            }
            else if (prop == "matches") ShowToast("把火柴拖到炉膛点火");
            RenderRoom();
            e.Handled = true;
            return;
        }
        if (drawingWindow) { drawingWindow = false; Room.ReleaseMouseCapture(); }
    }

    private void BeginPropDrag(string prop, Point point, string asset, Rect artworkRect)
    {
        draggingProp = prop;
        propStart = point;
        propMoved = false;
        var rect = ArtRect(artworkRect.X, artworkRect.Y, artworkRect.Width, artworkRect.Height);
        var position = new Point(OffsetX + point.X * Scale, OffsetY + point.Y * Scale);
        propOffset = position - rect.TopLeft;
        propImage = AddImage(asset, rect);
        Panel.SetZIndex(propImage, 9);
        Room.CaptureMouse();
    }

    private void Window_DragOver(object sender, DragEventArgs e) => e.Effects = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Copy : DragDropEffects.None;
    private void Window_Drop(object sender, DragEventArgs e)
    {
        if (e.Data.GetData(DataFormats.FileDrop) is not string[] paths) return;
        var p = ArtPoint(e.GetPosition(Room));
        foreach (var path in paths)
        {
            if (p.X is > 1300 and < 1610 && p.Y is > 185 and < 500 && IsPhoto(path))
            {
                var count = items.Count(x => x.Kind == "photo");
                items.Add(new RoomItem { Path = path, Kind = "photo", X = 1315 + count % 3 * 90, Y = 210 + count / 3 * 120, Width = 80, Height = 110 });
            }
            else items.Add(new RoomItem { Path = path, Kind = "shelf" });
        }
        SaveState(); RenderRoom();
    }

    private static bool IsPhoto(string path) => new[] { ".png", ".jpg", ".jpeg", ".bmp", ".gif", ".webp", ".tif", ".tiff" }.Contains(Path.GetExtension(path), StringComparer.OrdinalIgnoreCase);
    private void AddFiles_Click(object sender, RoutedEventArgs e) => ImportFiles(false);
    private void AddPhotos_Click(object sender, RoutedEventArgs e) => ImportFiles(true);
    private void ImportFiles(bool photos)
    {
        var dialog = new OpenFileDialog { Multiselect = true, Title = photos ? "选择照片" : "选择要展示的文件" };
        if (photos) dialog.Filter = "图片|*.png;*.jpg;*.jpeg;*.bmp;*.gif;*.webp;*.tif;*.tiff";
        else dialog.Filter = "所有文件|*.*";
        if (dialog.ShowDialog(this) != true) return;
        foreach (var path in dialog.FileNames)
        {
            if (photos)
            {
                var count = items.Count(x => x.Kind == "photo");
                if (!items.Any(item => item.Path.Equals(path, StringComparison.OrdinalIgnoreCase))) items.Add(new RoomItem { Path = path, Kind = "photo", X = 1315 + count % 3 * 90,
                    Y = 210 + count / 3 * 120, Width = 80, Height = 110 });
            }
            else if (!items.Any(item => item.Path.Equals(path, StringComparison.OrdinalIgnoreCase))) items.Add(new RoomItem { Path = path, Kind = "shelf" });
        }
        SaveState(); RenderRoom();
    }

    private void Recycle(string path)
    {
        try
        {
            if (Directory.Exists(path))
                Microsoft.VisualBasic.FileIO.FileSystem.DeleteDirectory(path, Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs,
                    Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin);
            else
                Microsoft.VisualBasic.FileIO.FileSystem.DeleteFile(path, Microsoft.VisualBasic.FileIO.UIOption.OnlyErrorDialogs,
                    Microsoft.VisualBasic.FileIO.RecycleOption.SendToRecycleBin);
            items.RemoveAll(x => x.Path == path); SaveState(); RenderRoom(); ShowToast("已移入回收站");
            PlaySound("trash-drop.wav");
        }
        catch (Exception error) { ShowToast($"无法移入回收站：{error.Message}"); }
    }

    private void MoveIntoFolder(string source, string folder)
    {
        try
        {
            var destination = Path.Combine(folder, Path.GetFileName(source));
            if (File.Exists(destination) || Directory.Exists(destination)) { ShowToast("目标文件夹中已有同名文件"); return; }
            if (Directory.Exists(source)) Directory.Move(source, destination);
            else File.Move(source, destination);
            var item = items.FirstOrDefault(x => x.Path.Equals(source, StringComparison.OrdinalIgnoreCase));
            if (item is not null) item.Path = destination;
            SaveState(); RenderRoom(); ShowToast("文件已移入收纳盒");
        }
        catch (Exception error) { ShowToast($"移动失败：{error.Message}"); }
    }

    private void OpenPath(string path)
    {
        try { Process.Start(new ProcessStartInfo(path) { UseShellExecute = true }); }
        catch (Exception error) { ShowToast($"打开失败：{error.Message}"); }
    }

    private void ToggleMusic_Click(object sender, RoutedEventArgs e)
    {
        MusicCard.Visibility = MusicCard.Visibility == Visibility.Visible ? Visibility.Collapsed : Visibility.Visible;
        if (MusicCard.Visibility == Visibility.Visible)
        {
            var record = ArtRect(85, 570, 280, 215);
            Canvas.SetLeft(MusicCard, Math.Max(12, Math.Min(record.Right + 12, ActualWidth - MusicCard.Width - 12)));
            Canvas.SetTop(MusicCard, Math.Max(12, Math.Min(record.Top, ActualHeight - MusicCard.Height - 12)));
            RefreshPlaylist();
        }
        UpdateNowPlaying();
    }
    private void CloseMusic_Click(object sender, RoutedEventArgs e) => MusicCard.Visibility = Visibility.Collapsed;
    private void AddMusic_Click(object sender, RoutedEventArgs e)
    {
        var dialog = new OpenFileDialog { Multiselect = true, Filter = "音频|*.mp3;*.wav;*.wma;*.m4a;*.aac" };
        if (dialog.ShowDialog(this) != true) return;
        musicFiles.AddRange(dialog.FileNames.Where(path => !musicFiles.Contains(path, StringComparer.OrdinalIgnoreCase)));
        SaveState();
        if (musicFiles.Count > 0 && player.Source is null) PlayLocal(0);
        UpdateNowPlaying();
    }
    private void LocalToggle_Click(object sender, RoutedEventArgs e)
    {
        if (player.Source is null) { if (musicFiles.Count == 0) AddMusic_Click(sender, e); else PlayLocal(0); }
        else if (localPlaying) { player.Pause(); localPlaying = false; }
        else { player.Play(); localPlaying = true; }
        UpdateNowPlaying();
    }
    private void PlayLocal(int index)
    {
        if (musicFiles.Count == 0) return;
        index = (index % musicFiles.Count + musicFiles.Count) % musicFiles.Count;
        player.Open(new Uri(musicFiles[index])); player.Play(); localPlaying = true; UpdateNowPlaying();
    }
    private void LocalPrevious_Click(object sender, RoutedEventArgs e) => PlayLocal(CurrentMusicIndex() - 1);
    private void LocalNext_Click(object sender, RoutedEventArgs e) => PlayLocal(CurrentMusicIndex() + 1);
    private int CurrentMusicIndex() => player.Source is null ? 0 : Math.Max(0, musicFiles.FindIndex(path =>
        path.Equals(player.Source.LocalPath, StringComparison.OrdinalIgnoreCase)));
    private void UpdateNowPlaying()
    {
        LocalSource.Background = new SolidColorBrush((Color)ColorConverter.ConvertFromString(netEaseSelected ? "#594638" : "#48694D"));
        NetEaseSource.Background = new SolidColorBrush((Color)ColorConverter.ConvertFromString(netEaseSelected ? "#48694D" : "#594638"));
        Timeline.Visibility = netEaseSelected ? Visibility.Collapsed : Visibility.Visible;
        Playlist.Visibility = netEaseSelected ? Visibility.Collapsed : Visibility.Visible;
        MusicAction.Content = netEaseSelected ? "在网易云中选歌" : "添加音乐…";
        NowPlaying.Text = netEaseSelected ? "网易云音乐" : player.Source is null ? "放一首圣诞音乐" : Path.GetFileNameWithoutExtension(player.Source.LocalPath);
        MusicStatus.Text = netEaseSelected ? "打开网易云音乐后使用播放控制" : musicFiles.Count == 0 ? "添加喜欢的歌曲或纯音乐" : localPlaying ? "正在播放" : "已暂停";
        PlayButton.Content = !netEaseSelected && localPlaying ? "❚❚" : "▶";
        if (!netEaseSelected)
        {
            var duration = player.NaturalDuration.HasTimeSpan ? player.NaturalDuration.TimeSpan : TimeSpan.Zero;
            Elapsed.Text = FormatTime(player.Position);
            Duration.Text = FormatTime(duration);
            if (System.Windows.Input.Mouse.LeftButton == MouseButtonState.Released)
                MusicProgress.Value = duration.TotalSeconds > 0 ? Math.Clamp(player.Position.TotalSeconds / duration.TotalSeconds, 0, 1) : 0;
        }
    }

    private static string FormatTime(TimeSpan time) => $"{(int)time.TotalMinutes}:{time.Seconds:00}";
    private void RefreshPlaylist()
    {
        updatingPlaylist = true;
        Playlist.Items.Clear();
        foreach (var path in musicFiles) Playlist.Items.Add(Path.GetFileNameWithoutExtension(path));
        if (player.Source is not null) Playlist.SelectedIndex = CurrentMusicIndex();
        updatingPlaylist = false;
    }
    private void LocalSource_Click(object sender, RoutedEventArgs e) { netEaseSelected = false; RefreshPlaylist(); UpdateNowPlaying(); }
    private void NetEaseSource_Click(object sender, RoutedEventArgs e) { netEaseSelected = true; UpdateNowPlaying(); }
    private void Previous_Click(object sender, RoutedEventArgs e) { if (netEaseSelected) NetEasePrevious_Click(sender, e); else { LocalPrevious_Click(sender, e); RefreshPlaylist(); } }
    private void Play_Click(object sender, RoutedEventArgs e) { if (netEaseSelected) NetEaseToggle_Click(sender, e); else LocalToggle_Click(sender, e); }
    private void Next_Click(object sender, RoutedEventArgs e) { if (netEaseSelected) NetEaseNext_Click(sender, e); else { LocalNext_Click(sender, e); RefreshPlaylist(); } }
    private void MusicAction_Click(object sender, RoutedEventArgs e) { if (netEaseSelected) OpenNetEase_Click(sender, e); else { AddMusic_Click(sender, e); RefreshPlaylist(); } }
    private void Playlist_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!updatingPlaylist && Playlist.SelectedIndex >= 0) PlayLocal(Playlist.SelectedIndex);
    }
    private void MusicProgress_MouseUp(object sender, MouseButtonEventArgs e)
    {
        if (player.NaturalDuration.HasTimeSpan) player.Position = TimeSpan.FromSeconds(player.NaturalDuration.TimeSpan.TotalSeconds * MusicProgress.Value);
    }

    private void SetupTray()
    {
        var menu = new System.Windows.Forms.ContextMenuStrip();
        menu.Items.Add("添加文件到书架…", null, (_, _) => { ShowRoom(); ImportFiles(false); });
        menu.Items.Add("添加图片到照片墙…", null, (_, _) => { ShowRoom(); ImportFiles(true); });
        menu.Items.Add("显示房间", null, (_, _) => ShowRoom());
        menu.Items.Add("隐藏房间", null, (_, _) => Hide_Click(this, new RoutedEventArgs()));
        menu.Items.Add("退出 Little Living", null, (_, _) => Close());
        tray.Icon = System.Drawing.SystemIcons.Application;
        tray.Text = "Little Living";
        tray.ContextMenuStrip = menu;
        tray.DoubleClick += (_, _) => ShowRoom();
        tray.Visible = true;
    }
    private void ShowRoom() { Show(); WindowState = WindowState.Maximized; Activate(); }

    private const uint KeyeventfKeyup = 0x0002;
    private const ushort VkMediaNextTrack = 0xB0, VkMediaPreviousTrack = 0xB1, VkMediaPlayPause = 0xB3;
    [DllImport("user32.dll")] private static extern void keybd_event(byte virtualKey, byte scan, uint flags, UIntPtr extraInfo);
    private static void MediaKey(ushort key) { keybd_event((byte)key, 0, 0, UIntPtr.Zero); keybd_event((byte)key, 0, KeyeventfKeyup, UIntPtr.Zero); }
    private bool FocusNetEase()
    {
        var process = Process.GetProcessesByName("cloudmusic").FirstOrDefault(p => !p.HasExited);
        if (process?.MainWindowHandle == IntPtr.Zero || process is null)
        {
            ShowToast("请先打开网易云音乐，再使用媒体控制");
            return false;
        }
        SetForegroundWindow(process.MainWindowHandle);
        return true;
    }
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr handle);
    private void NetEaseToggle_Click(object sender, RoutedEventArgs e) { if (FocusNetEase()) MediaKey(VkMediaPlayPause); }
    private void NetEasePrevious_Click(object sender, RoutedEventArgs e) { if (FocusNetEase()) MediaKey(VkMediaPreviousTrack); }
    private void NetEaseNext_Click(object sender, RoutedEventArgs e) { if (FocusNetEase()) MediaKey(VkMediaNextTrack); }
    private void OpenNetEase_Click(object sender, RoutedEventArgs e)
    {
        try { Process.Start(new ProcessStartInfo("neteasecloudmusic://") { UseShellExecute = true }); }
        catch { ShowToast("未能打开网易云音乐，请先安装 Windows 客户端"); }
    }

    private void Hide_Click(object sender, RoutedEventArgs e) => WindowState = WindowState.Minimized;
    private void Exit_Click(object sender, RoutedEventArgs e) => Close();
    private void Window_KeyDown(object sender, KeyEventArgs e)
    {
        if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.V) PasteFiles();
        else if (Keyboard.Modifiers == ModifierKeys.Control && e.Key == Key.A) ShowToast("桌面文件可拖动整理到书架或照片墙");
        else if (e.Key == Key.Escape) { if (MusicCard.Visibility == Visibility.Visible) MusicCard.Visibility = Visibility.Collapsed; else WindowState = WindowState.Minimized; }
        else if (Keyboard.Modifiers == (ModifierKeys.Control | ModifierKeys.Shift) && e.Key == Key.M) ToggleMusic_Click(this, new RoutedEventArgs());
    }
    private void PasteFiles()
    {
        if (!Clipboard.ContainsFileDropList()) return;
        var files = Clipboard.GetFileDropList(); var errors = 0;
        foreach (string source in files)
        {
            try
            {
                var destination = Path.Combine(desktop, Path.GetFileName(source));
                if (File.Exists(destination) || Directory.Exists(destination)) destination = Path.Combine(desktop, $"{Path.GetFileNameWithoutExtension(source)} - copy{Path.GetExtension(source)}");
                if (Directory.Exists(source)) CopyDirectory(source, destination); else File.Copy(source, destination);
            }
            catch { errors++; }
        }
        RenderRoom(); ShowToast(errors == 0 ? "已粘贴到桌面" : $"{errors} 个项目复制失败");
    }
    private static void CopyDirectory(string source, string destination)
    {
        Directory.CreateDirectory(destination);
        foreach (var file in Directory.GetFiles(source)) File.Copy(file, Path.Combine(destination, Path.GetFileName(file)));
        foreach (var dir in Directory.GetDirectories(source)) CopyDirectory(dir, Path.Combine(destination, Path.GetFileName(dir)));
    }

    private void LoadState()
    {
        try { if (File.Exists(statePath)) { var state = JsonSerializer.Deserialize<RoomState>(File.ReadAllText(statePath)); if (state is not null) { items.AddRange(state.Items); lampOn = state.LampOn; fireOn = state.FireOn; musicFiles.AddRange(state.MusicFiles); } } }
        catch { }
    }
    private void SaveState()
    {
        try { Directory.CreateDirectory(Path.GetDirectoryName(statePath)!); File.WriteAllText(statePath, JsonSerializer.Serialize(new RoomState(items, lampOn, fireOn, musicFiles))); }
        catch (Exception error) { ShowToast($"保存房间状态失败：{error.Message}"); }
    }
    private void ShowToast(string message)
    {
        ToastText.Text = message; Toast.Visibility = Visibility.Visible;
        var timer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(2.5) };
        timer.Tick += (_, _) => { Toast.Visibility = Visibility.Collapsed; timer.Stop(); }; timer.Start();
    }
    private void PlaySound(string filename)
    {
        try
        {
            if (!sounds.TryGetValue(filename, out var sound))
            {
                sound = new System.Media.SoundPlayer(Asset($"Sounds/{filename}"));
                sounds[filename] = sound;
            }
            sound.Play();
        }
        catch { }
    }
}

public sealed class RoomItem
{
    public string Path { get; set; } = "";
    public string Kind { get; set; } = "shelf";
    public double X { get; set; }
    public double Y { get; set; }
    public double Width { get; set; }
    public double Height { get; set; }
}
public sealed record RoomState(List<RoomItem> Items, bool LampOn, bool FireOn, List<string> MusicFiles);

public sealed class RelayCommand(Action execute) : System.Windows.Input.ICommand
{
    public event EventHandler? CanExecuteChanged { add { } remove { } }
    public bool CanExecute(object? parameter) => true;
    public void Execute(object? parameter) => execute();
}
