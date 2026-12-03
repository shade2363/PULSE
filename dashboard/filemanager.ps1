# Pulse Files: a Finder-style file manager (original design and code, no Apple assets).
#   filemanager.ps1 [-Path C:\some\folder]
#   filemanager.ps1 -Snapshot out.png [-Path ...]   render the window to a PNG (for checking the look) and exit
# Keys: Enter open | Backspace or Alt+Left back | Alt+Right forward | Alt+Up enclosing folder | Space quick look
#       F2 rename | Delete move to Recycle Bin | Ctrl+C / X / V | Ctrl+Shift+N new folder | Ctrl+F search
#       Ctrl+1 icons, Ctrl+2 list, Ctrl+3 columns (Left/Right move between columns) | Ctrl+Shift+. show hidden files
param([string]$Path = '', [string]$Snapshot = '', [string]$StartView = 'icons')

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Drawing, Microsoft.VisualBasic

Add-Type -ReferencedAssemblies PresentationFramework, PresentationCore, WindowsBase, System.Xaml -TypeDefinition @'
using System; using System.ComponentModel; using System.Windows.Media; using System.Runtime.InteropServices;
public class FileItem : INotifyPropertyChanged {
  public string Name { get; set; } public string FullPath { get; set; } public bool IsDir { get; set; }
  public string Kind { get; set; } public string SizeText { get; set; } public string Modified { get; set; }
  public string Ext { get; set; } public long Size { get; set; } public DateTime ModTime { get; set; } public bool IsDrive { get; set; }
  ImageSource icon;
  public ImageSource Icon { get { return icon; } set { icon = value; if (PropertyChanged != null) PropertyChanged(this, new PropertyChangedEventArgs("Icon")); } }
  public event PropertyChangedEventHandler PropertyChanged;
}
public static class FmNative {
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern uint PrivateExtractIcons(string file, int index, int cx, int cy, IntPtr[] phicon, uint[] piconid, uint n, uint flags);
  [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr h);
  public static IntPtr IconHandle(string path, int size) {
    IntPtr[] ic = new IntPtr[1]; uint[] id = new uint[1];
    uint n = PrivateExtractIcons(path, 0, size, size, ic, id, 1, 0);
    return (n >= 1 && n != 0xFFFFFFFF) ? ic[0] : IntPtr.Zero;
  }
}
'@

# ---------- icons (drawn, Mac-like) ----------
function New-Brush($hex) { $b = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($hex)); $b.Freeze(); $b }
function New-Grad($c1, $c2) {
  $g = New-Object System.Windows.Media.LinearGradientBrush ([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($c1)), ([System.Windows.Media.Color][System.Windows.Media.ColorConverter]::ConvertFromString($c2)), 90
  $g.Freeze(); $g
}
function Render-Icon($dv) {
  $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap(256, 256, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
  $rtb.Render($dv); $rtb.Freeze(); $rtb
}
function Make-FolderIcon {
  $dv = New-Object System.Windows.Media.DrawingVisual; $dc = $dv.RenderOpen()
  $dc.DrawRoundedRectangle((New-Grad '#FF5BB5F5' '#FF3A8FE0'), $null, (New-Object System.Windows.Rect(14, 38, 108, 60)), 16, 16)          # back tab
  $dc.DrawRoundedRectangle((New-Grad '#FF6CC6FF' '#FF2F86E6'), $null, (New-Object System.Windows.Rect(14, 66, 228, 150)), 20, 20)         # body
  $dc.DrawRoundedRectangle((New-Brush '#26FFFFFF'), $null, (New-Object System.Windows.Rect(14, 66, 228, 14)), 8, 8)                       # top sheen
  $dc.Close(); Render-Icon $dv
}
function Make-DriveIcon {
  $dv = New-Object System.Windows.Media.DrawingVisual; $dc = $dv.RenderOpen()
  $dc.DrawRoundedRectangle((New-Grad '#FFD9DADF' '#FF8E9099'), $null, (New-Object System.Windows.Rect(20, 70, 216, 116)), 22, 22)
  $dc.DrawRoundedRectangle((New-Brush '#33000000'), $null, (New-Object System.Windows.Rect(36, 150, 120, 12)), 6, 6)
  $dc.DrawEllipse((New-Brush '#FF34C759'), $null, (New-Object System.Windows.Point(206, 156)), 8, 8)
  $dc.Close(); Render-Icon $dv
}
function Make-DocIcon($label, $color) {
  $dv = New-Object System.Windows.Media.DrawingVisual; $dc = $dv.RenderOpen()
  $dc.DrawRoundedRectangle((New-Grad '#FFFFFFFF' '#FFD7D8DE'), $null, (New-Object System.Windows.Rect(52, 14, 152, 220)), 16, 16)
  $fold = New-Object System.Windows.Media.StreamGeometry; $ctx = $fold.Open()
  $ctx.BeginFigure((New-Object System.Windows.Point(160, 14)), $true, $true)
  $ctx.LineTo((New-Object System.Windows.Point(204, 58)), $true, $false); $ctx.LineTo((New-Object System.Windows.Point(176, 58)), $true, $false)
  $ctx.QuadraticBezierTo((New-Object System.Windows.Point(160, 58)), (New-Object System.Windows.Point(160, 42)), $true, $false); $ctx.Close(); $fold.Freeze()
  $dc.DrawGeometry((New-Brush '#FFB8BAC4'), $null, $fold)
  if ($label) {
    $dc.DrawRoundedRectangle((New-Brush $color), $null, (New-Object System.Windows.Rect(68, 160, 120, 52)), 12, 12)
    $size = if ($label.Length -le 3) { 34 } elseif ($label.Length -eq 4) { 28 } else { 22 }
    $ft = New-Object System.Windows.Media.FormattedText($label, [Globalization.CultureInfo]::InvariantCulture, [System.Windows.FlowDirection]::LeftToRight, (New-Object System.Windows.Media.Typeface('Segoe UI Semibold')), $size, [System.Windows.Media.Brushes]::White)
    $px = 128 - $ft.Width / 2; $py = 186 - $ft.Height / 2
    $dc.DrawText($ft, (New-Object System.Windows.Point -ArgumentList $px, $py))
  }
  $dc.Close(); Render-Icon $dv
}
$script:iconCache = @{}
$catMap = @{}
foreach ($e in 'jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp', 'tif', 'tiff', 'heic', 'svg', 'ico') { $catMap[$e] = '#FFAF52DE' }
foreach ($e in 'mp4', 'mkv', 'mov', 'avi', 'webm', 'wmv', 'm4v') { $catMap[$e] = '#FFFF375F' }
foreach ($e in 'mp3', 'wav', 'flac', 'ogg', 'm4a', 'aac') { $catMap[$e] = '#FFFF9F0A' }
foreach ($e in 'zip', 'rar', '7z', 'tar', 'gz') { $catMap[$e] = '#FF8E8E93' }
foreach ($e in 'js', 'ts', 'json', 'html', 'css', 'py', 'ps1', 'cs', 'cpp', 'c', 'h', 'java', 'rs', 'go', 'xml', 'yml', 'yaml', 'bat', 'cmd', 'sh', 'lua', 'psc', 'esp', 'esm') { $catMap[$e] = '#FF30B0C7' }
foreach ($e in 'txt', 'md', 'log', 'ini', 'cfg', 'doc', 'docx', 'rtf') { $catMap[$e] = '#FF0A84FF' }
foreach ($e in 'pdf') { $catMap[$e] = '#FFFF3B30' }
foreach ($e in 'xls', 'xlsx', 'csv') { $catMap[$e] = '#FF34C759' }
function Get-TypeIcon($item) {
  if ($item.IsDrive) { $k = 'drive'; if (-not $script:iconCache.ContainsKey($k)) { $script:iconCache[$k] = Make-DriveIcon }; return $script:iconCache[$k] }
  if ($item.IsDir) { $k = 'folder'; if (-not $script:iconCache.ContainsKey($k)) { $script:iconCache[$k] = Make-FolderIcon }; return $script:iconCache[$k] }
  $ext = $item.Ext
  $k = "doc:$ext"
  if (-not $script:iconCache.ContainsKey($k)) {
    $label = if ($ext) { $ext.ToUpper() } else { '' }
    if ($label.Length -gt 5) { $label = $label.Substring(0, 5) }
    $col = if ($catMap.ContainsKey($ext)) { $catMap[$ext] } else { '#FF636366' }
    $script:iconCache[$k] = Make-DocIcon $label $col
  }
  return $script:iconCache[$k]
}

# ---------- window ----------
$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        xmlns:shell="clr-namespace:System.Windows.Shell;assembly=PresentationFramework"
        Title="Pulse Files" Width="1060" Height="680" MinWidth="680" MinHeight="420" WindowStyle="None" ResizeMode="CanResize"
        Background="#FF1F1F23" Foreground="#FFEDEDED" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="13"
        UseLayoutRounding="True" SnapsToDevicePixels="True" WindowStartupLocation="CenterScreen">
  <shell:WindowChrome.WindowChrome>
    <shell:WindowChrome CaptionHeight="52" ResizeBorderThickness="6" GlassFrameThickness="0" CornerRadius="0" UseAeroCaptionButtons="False"/>
  </shell:WindowChrome.WindowChrome>
  <Window.Resources>
    <Style x:Key="Tb" TargetType="Button">
      <Setter Property="Foreground" Value="#FFD0D0D6"/><Setter Property="FontFamily" Value="Segoe MDL2 Assets"/><Setter Property="FontSize" Value="14"/>
      <Setter Property="Width" Value="34"/><Setter Property="Height" Value="28"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="shell:WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="Button">
        <Border x:Name="B" CornerRadius="7" Background="{TemplateBinding Background}"><ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#22FFFFFF"/></Trigger>
          <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.3"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
      <Setter Property="Background" Value="Transparent"/>
    </Style>
    <Style x:Key="IconItem" TargetType="ListViewItem">
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListViewItem">
        <Border x:Name="B" CornerRadius="9" Padding="6" Margin="3" Background="Transparent"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#14FFFFFF"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="B" Property="Background" Value="#552F7BF6"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
      <Setter Property="Focusable" Value="True"/>
    </Style>
    <Style x:Key="RowItem" TargetType="ListViewItem">
      <Setter Property="Foreground" Value="#FFEDEDED"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ListViewItem">
        <Border x:Name="B" CornerRadius="6" Padding="8,3" Margin="6,0" Background="Transparent"><ContentPresenter/></Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="B" Property="Background" Value="#12FFFFFF"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="B" Property="Background" Value="#FF2F6FE0"/></Trigger>
        </ControlTemplate.Triggers></ControlTemplate></Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="11"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Template"><Setter.Value><ControlTemplate TargetType="ScrollBar">
        <Grid Background="Transparent"><Track x:Name="PART_Track" IsDirectionReversed="True">
          <Track.DecreaseRepeatButton><RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0"/></Track.DecreaseRepeatButton>
          <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="4" Background="#55FFFFFF" Margin="2,2,2,2"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          <Track.IncreaseRepeatButton><RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0"/></Track.IncreaseRepeatButton>
        </Track></Grid>
        <ControlTemplate.Triggers><Trigger Property="Orientation" Value="Horizontal"><Setter TargetName="PART_Track" Property="IsDirectionReversed" Value="False"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate></Setter.Value></Setter>
      <Style.Triggers><Trigger Property="Orientation" Value="Horizontal"><Setter Property="Width" Value="Auto"/><Setter Property="Height" Value="11"/></Trigger></Style.Triggers>
    </Style>
    <DataTemplate x:Key="ColTpl">
      <Grid Height="26">
        <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <Image Source="{Binding Icon}" Width="20" Height="20" Margin="0,0,9,0" RenderOptions.BitmapScalingMode="Fant"/>
        <TextBlock Grid.Column="1" Text="{Binding Name}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
        <TextBlock Grid.Column="2" Text="&#xE76C;" FontFamily="Segoe MDL2 Assets" FontSize="10" Foreground="#FF9A9AA2" VerticalAlignment="Center" Margin="8,0,2,0">
          <TextBlock.Style><Style TargetType="TextBlock"><Setter Property="Visibility" Value="Collapsed"/>
            <Style.Triggers><DataTrigger Binding="{Binding IsDir}" Value="True"><Setter Property="Visibility" Value="Visible"/></DataTrigger></Style.Triggers></Style></TextBlock.Style>
        </TextBlock>
      </Grid>
    </DataTemplate>
    <DataTemplate x:Key="IconTpl">
      <StackPanel Width="104" ToolTip="{Binding Name}">
        <Image Source="{Binding Icon}" Width="68" Height="68" Margin="0,2,0,6" RenderOptions.BitmapScalingMode="Fant"/>
        <TextBlock Text="{Binding Name}" TextAlignment="Center" TextWrapping="Wrap" TextTrimming="CharacterEllipsis" MaxHeight="34" FontSize="12" LineHeight="16" Foreground="#FFEDEDED"/>
      </StackPanel>
    </DataTemplate>
    <DataTemplate x:Key="RowTpl">
      <Grid Height="26">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="190"/><ColumnDefinition Width="90"/><ColumnDefinition Width="150"/></Grid.ColumnDefinitions>
        <StackPanel Orientation="Horizontal"><Image Source="{Binding Icon}" Width="20" Height="20" Margin="0,0,9,0" RenderOptions.BitmapScalingMode="Fant"/>
          <TextBlock Text="{Binding Name}" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/></StackPanel>
        <TextBlock Grid.Column="1" Text="{Binding Modified}" VerticalAlignment="Center" Foreground="#FFA0A0A8" TextTrimming="CharacterEllipsis"/>
        <TextBlock Grid.Column="2" Text="{Binding SizeText}" VerticalAlignment="Center" Foreground="#FFA0A0A8" TextAlignment="Right" Margin="0,0,14,0"/>
        <TextBlock Grid.Column="3" Text="{Binding Kind}" VerticalAlignment="Center" Foreground="#FFA0A0A8" TextTrimming="CharacterEllipsis"/>
      </Grid>
    </DataTemplate>
  </Window.Resources>
  <Grid Background="#FF1F1F23">
    <Grid.ColumnDefinitions><ColumnDefinition Width="214"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>

    <Border Grid.Column="0" Background="#FF29292E" BorderBrush="#FF111114" BorderThickness="0,0,1,0">
      <Grid>
        <Grid.RowDefinitions><RowDefinition Height="52"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <StackPanel x:Name="Lights" Orientation="Horizontal" Margin="18,0,0,0" VerticalAlignment="Center" HorizontalAlignment="Left" shell:WindowChrome.IsHitTestVisibleInChrome="True" Background="Transparent"/>
        <ScrollViewer Grid.Row="1" VerticalScrollBarVisibility="Auto"><StackPanel x:Name="Side" Margin="10,2,10,10"/></ScrollViewer>
      </Grid>
    </Border>

    <Grid Grid.Column="1">
      <Grid.RowDefinitions><RowDefinition Height="52"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="28"/></Grid.RowDefinitions>
      <Border Background="#FF2A2A2F" BorderBrush="#FF111114" BorderThickness="0,0,0,1">
        <Grid Margin="12,0,14,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
            <Button x:Name="BtnBack" Style="{StaticResource Tb}" Content="&#xE76B;" ToolTip="Back"/>
            <Button x:Name="BtnFwd" Style="{StaticResource Tb}" Content="&#xE76C;" ToolTip="Forward"/>
            <StackPanel Margin="12,0,0,0" VerticalAlignment="Center">
              <TextBlock x:Name="Title" FontSize="15" FontWeight="SemiBold" Foreground="White"/>
              <TextBlock x:Name="Sub" FontSize="11" Foreground="#FF9A9AA2"/>
            </StackPanel>
          </StackPanel>
          <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
            <Button x:Name="BtnIcons" Style="{StaticResource Tb}" Content="&#xE80A;" ToolTip="as Icons (Ctrl+1)"/>
            <Button x:Name="BtnList" Style="{StaticResource Tb}" Content="&#xE8FD;" ToolTip="as List (Ctrl+2)"/>
            <Button x:Name="BtnCols" Style="{StaticResource Tb}" Content="&#x25A5;" FontFamily="Segoe UI Symbol" FontSize="17" ToolTip="as Columns (Ctrl+3)"/>
            <Button x:Name="BtnNew" Style="{StaticResource Tb}" Content="&#xE8F4;" ToolTip="New Folder (Ctrl+Shift+N)" Margin="6,0,10,0"/>
            <Border CornerRadius="8" Background="#FF3A3A40" Width="190" Height="28" shell:WindowChrome.IsHitTestVisibleInChrome="True">
              <Grid>
                <StackPanel x:Name="SearchHint" Orientation="Horizontal" Margin="10,0,0,0" VerticalAlignment="Center" IsHitTestVisible="False"><TextBlock Text="&#xE721;" FontFamily="Segoe MDL2 Assets" FontSize="12" Foreground="#FF8E8E96" VerticalAlignment="Center"/><TextBlock Text="Search" Foreground="#FF8E8E96" Margin="8,0,0,0"/></StackPanel>
                <TextBox x:Name="Search" Background="Transparent" BorderThickness="0" Foreground="White" CaretBrush="White" VerticalContentAlignment="Center" Margin="8,0,8,0"/>
              </Grid>
            </Border>
          </StackPanel>
        </Grid>
      </Border>

      <Border x:Name="TabRow" Grid.Row="1" Visibility="Collapsed" Background="#FF252529" BorderBrush="#FF111114" BorderThickness="0,0,0,1" Height="34">
        <ScrollViewer HorizontalScrollBarVisibility="Hidden" VerticalScrollBarVisibility="Disabled"><StackPanel x:Name="TabBar" Orientation="Horizontal" Margin="10,0" VerticalAlignment="Center"/></ScrollViewer>
      </Border>

      <Grid Grid.Row="2">
        <ListView x:Name="IconView" Background="Transparent" BorderThickness="0" SelectionMode="Extended" ItemContainerStyle="{StaticResource IconItem}" ItemTemplate="{StaticResource IconTpl}"
                  ScrollViewer.HorizontalScrollBarVisibility="Disabled" Padding="10,10,10,10" AllowDrop="False">
          <ListView.ItemsPanel><ItemsPanelTemplate><WrapPanel/></ItemsPanelTemplate></ListView.ItemsPanel>
        </ListView>
        <Grid x:Name="ListPane" Visibility="Collapsed">
          <Grid.RowDefinitions><RowDefinition Height="28"/><RowDefinition Height="*"/></Grid.RowDefinitions>
          <Grid Margin="14,0,6,0" Background="#FF222226">
            <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="190"/><ColumnDefinition Width="90"/><ColumnDefinition Width="150"/></Grid.ColumnDefinitions>
            <TextBlock Text="Name" Margin="30,0,0,0" VerticalAlignment="Center" Foreground="#FF9A9AA2" FontSize="12"/>
            <TextBlock Grid.Column="1" Text="Date Modified" VerticalAlignment="Center" Foreground="#FF9A9AA2" FontSize="12"/>
            <TextBlock Grid.Column="2" Text="Size" VerticalAlignment="Center" TextAlignment="Right" Margin="0,0,14,0" Foreground="#FF9A9AA2" FontSize="12"/>
            <TextBlock Grid.Column="3" Text="Kind" VerticalAlignment="Center" Foreground="#FF9A9AA2" FontSize="12"/>
          </Grid>
          <ListView x:Name="RowView" Grid.Row="1" Background="Transparent" BorderThickness="0" SelectionMode="Extended" ItemContainerStyle="{StaticResource RowItem}" ItemTemplate="{StaticResource RowTpl}"
                    ScrollViewer.HorizontalScrollBarVisibility="Disabled" Padding="0,4,0,4"/>
        </Grid>
        <ScrollViewer x:Name="ColScroll" Visibility="Collapsed" HorizontalScrollBarVisibility="Auto" VerticalScrollBarVisibility="Disabled" Background="Transparent">
          <StackPanel x:Name="ColStack" Orientation="Horizontal" VerticalAlignment="Stretch"/>
        </ScrollViewer>
        <TextBlock x:Name="Empty" Text="This folder is empty" Foreground="#FF7A7A82" FontSize="15" HorizontalAlignment="Center" VerticalAlignment="Center" Visibility="Collapsed" IsHitTestVisible="False"/>
      </Grid>

      <Border Grid.Row="3" Background="#FF2A2A2F" BorderBrush="#FF111114" BorderThickness="0,1,0,0">
        <Grid Margin="14,0">
          <TextBlock x:Name="PathText" Foreground="#FF9A9AA2" FontSize="11.5" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" HorizontalAlignment="Left" MaxWidth="560"/>
          <TextBlock x:Name="CountText" Foreground="#FF9A9AA2" FontSize="11.5" VerticalAlignment="Center" HorizontalAlignment="Right"/>
        </Grid>
      </Border>
    </Grid>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Parse($xaml)
foreach ($n in 'Lights', 'Side', 'BtnBack', 'BtnFwd', 'BtnIcons', 'BtnList', 'BtnNew', 'Title', 'Sub', 'Search', 'SearchHint', 'IconView', 'RowView', 'ListPane', 'BtnCols', 'ColScroll', 'ColStack', 'Empty', 'PathText', 'CountText', 'TabRow', 'TabBar') { Set-Variable -Name "ui$n" -Value $win.FindName($n) -Scope Script }

# ---------- state ----------
$script:cwd = $null; $script:back = New-Object System.Collections.Stack; $script:fwd = New-Object System.Collections.Stack
$script:showHidden = $false; $script:view = 'icons'; $script:clip = @{ paths = @(); cut = $false }; $script:all = @(); $script:thumbQ = New-Object System.Collections.Queue; $script:colActive = $null
$home_ = [Environment]::GetFolderPath('UserProfile')

function Fmt-Size($b) {
  if ($b -ge 1GB) { return ('{0:N1} GB' -f ($b / 1GB)) } if ($b -ge 1MB) { return ('{0:N1} MB' -f ($b / 1MB)) } if ($b -ge 1KB) { return ('{0:N0} KB' -f ($b / 1KB)) } return "$b bytes"
}
$kindNames = @{ jpg = 'JPEG image'; jpeg = 'JPEG image'; png = 'PNG image'; gif = 'GIF image'; bmp = 'BMP image'; webp = 'WebP image'; pdf = 'PDF document'; txt = 'Plain text'; md = 'Markdown'; exe = 'Application'; lnk = 'Shortcut'; zip = 'ZIP archive'; mp4 = 'MPEG-4 movie'; mp3 = 'MP3 audio'; wav = 'WAV audio'; json = 'JSON'; js = 'JavaScript'; ps1 = 'PowerShell script'; docx = 'Word document'; xlsx = 'Excel spreadsheet'; ini = 'Configuration'; log = 'Log file' }
$imgExt = @('jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp', 'tif', 'tiff')
$textExt = @('txt', 'md', 'log', 'ini', 'cfg', 'json', 'js', 'ts', 'css', 'html', 'xml', 'yml', 'yaml', 'ps1', 'bat', 'cmd', 'py', 'cs', 'cpp', 'c', 'h', 'csv', 'psc', 'lua', 'sh', 'java', 'rs', 'go')

function New-Item2($fi) {
  $it = New-Object FileItem
  $it.Name = $fi.Name; $it.FullPath = $fi.FullName; $it.IsDir = $fi.PSIsContainer; $it.ModTime = $fi.LastWriteTime
  $it.Modified = $fi.LastWriteTime.ToString('MMM d, yyyy \a\t h:mm tt')
  if ($it.IsDir) { $it.Kind = 'Folder'; $it.SizeText = '--'; $it.Ext = '' }
  else {
    $it.Ext = $fi.Extension.TrimStart('.').ToLower(); $it.Size = $fi.Length; $it.SizeText = Fmt-Size $fi.Length
    $it.Kind = if ($kindNames.ContainsKey($it.Ext)) { $kindNames[$it.Ext] } elseif ($it.Ext) { "$($it.Ext.ToUpper()) file" } else { 'Document' }
  }
  $it.Icon = Get-TypeIcon $it
  if (-not $it.IsDir -and $imgExt -contains $it.Ext -and $fi.Length -lt 30MB) { $script:thumbQ.Enqueue($it) }
  elseif (-not $it.IsDir -and ($it.Ext -eq 'exe' -or $it.Ext -eq 'ico')) { $script:thumbQ.Enqueue($it) }
  return $it
}

function Show-Items {
  $q = $uiSearch.Text.Trim()
  $items = $script:all
  if ($q) { $items = @($items | Where-Object { $_.Name -like "*$q*" }) }
  $uiIconView.ItemsSource = $items; $uiRowView.ItemsSource = $items
  if ($script:view -eq 'columns') { Build-Columns $items $script:restoreChain; $script:restoreChain = @() }
  $uiEmpty.Visibility = $(if ($items.Count -eq 0) { 'Visible' } else { 'Collapsed' })
  $uiEmpty.Text = $(if ($q) { 'No matches' } else { 'This folder is empty' })
  $uiCountText.Text = "$($items.Count) item$(if ($items.Count -ne 1) { 's' })"
}

function Read-Items([string]$path) {
  try { $children = @(Get-ChildItem -LiteralPath $path -Force -ErrorAction Stop) } catch { return $null }
  if (-not $script:showHidden) { $children = @($children | Where-Object { -not ($_.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) }) }
  $children = @($children | Sort-Object @{ e = { -not $_.PSIsContainer } }, @{ e = { $_.Name } })
  if ($children.Count -gt 3000) { $children = $children[0..2999] }
  return @($children | ForEach-Object { New-Item2 $_ })
}

function Go-To([string]$path, [bool]$record = $true) {
  if ($path -eq '::drives::') {
    $script:all = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object {
      $it = New-Object FileItem; $it.Name = "$($_.VolumeLabel) ($($_.Name.TrimEnd('\')))"; $it.FullPath = $_.Name; $it.IsDir = $true; $it.IsDrive = $true; $it.Kind = 'Drive'
      $it.SizeText = (Fmt-Size $_.TotalSize); $it.Modified = "$(Fmt-Size $_.AvailableFreeSpace) free"; $it.Icon = Get-TypeIcon $it; $it })
    if ($record -and $script:cwd) { $script:back.Push($script:cwd); $script:fwd.Clear() }
    $script:cwd = $path; $uiTitle.Text = 'This PC'; $uiSub.Text = ''; $uiPathText.Text = 'This PC'
    Show-Items; Update-Nav; Render-Tabs; return
  }
  if (-not (Test-Path -LiteralPath $path -PathType Container)) { return }
  $chain = @(); if ($script:view -eq 'columns' -and -not $record -and $path -eq $script:cwd) { $chain = @(Column-Chain) }
  $script:thumbQ.Clear()
  $list = Read-Items $path
  if ($null -eq $list) { [System.Windows.MessageBox]::Show("Can't open this folder.", 'Pulse Files') | Out-Null; return }
  if ($record -and $script:cwd) { $script:back.Push($script:cwd); $script:fwd.Clear() }
  $script:cwd = $path
  $script:all = @($list)
  $script:restoreChain = $chain
  $uiSearch.Text = ''
  $leaf = Split-Path $path -Leaf; if (-not $leaf) { $leaf = $path }
  $uiTitle.Text = $leaf; $win.Title = "$leaf - Pulse Files"
  try { $d = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($path)); $uiSub.Text = "$(Fmt-Size $d.AvailableFreeSpace) available" } catch { $uiSub.Text = '' }
  $uiPathText.Text = $path
  Show-Items; Update-Nav; Highlight-Side; Render-Tabs
}
function Update-Nav { $uiBtnBack.IsEnabled = ($script:back.Count -gt 0); $uiBtnFwd.IsEnabled = ($script:fwd.Count -gt 0) }
function Nav-Back { if ($script:back.Count -gt 0) { $script:fwd.Push($script:cwd); $p = $script:back.Pop(); Go-To $p $false } }
function Nav-Fwd { if ($script:fwd.Count -gt 0) { $script:back.Push($script:cwd); $p = $script:fwd.Pop(); Go-To $p $false } }
function Nav-Up { if ($script:cwd -and $script:cwd -ne '::drives::') { $p = Split-Path $script:cwd -Parent; if ($p) { Go-To $p } else { Go-To '::drives::' } } }

# ---------- column view ----------
function Column-Lists { @($uiColStack.Children | Where-Object { $_ -is [System.Windows.Controls.Border] -and $_.Child -is [System.Windows.Controls.ListView] } | ForEach-Object { $_.Child }) }
function Column-Chain { @(Column-Lists | ForEach-Object { $s = @($_.SelectedItems); if ($s.Count -eq 1) { $s[0].FullPath } else { $null } } | Where-Object { $_ }) }
function Scroll-ColsRight { $uiColScroll.Dispatcher.BeginInvoke([Action]{ $uiColScroll.ScrollToRightEnd() }, 'Background') | Out-Null }

function Add-Column($items) {
  $lv = New-Object System.Windows.Controls.ListView
  $lv.Background = New-Brush '#00000000'; $lv.BorderThickness = New-Object System.Windows.Thickness(0); $lv.SelectionMode = 'Extended'
  $lv.ItemContainerStyle = $win.FindResource('RowItem'); $lv.ItemTemplate = $win.FindResource('ColTpl'); $lv.Width = 252; $lv.Padding = New-Object System.Windows.Thickness(0, 6, 0, 6)
  [System.Windows.Controls.ScrollViewer]::SetHorizontalScrollBarVisibility($lv, 'Disabled')
  $lv.ItemsSource = $items
  $b = New-Object System.Windows.Controls.Border; $b.BorderBrush = New-Brush '#FF121215'; $b.BorderThickness = New-Object System.Windows.Thickness(0, 0, 1, 0); $b.Child = $lv
  $lv.Add_SelectionChanged({ param($s, $e) Column-Selected $s })
  $lv.Add_GotKeyboardFocus({ param($s, $e) $script:colActive = $s })
  $lv.Add_PreviewMouseLeftButtonDown({ param($s, $e) $script:colActive = $s })
  $lv.Add_MouseDoubleClick({ param($s, $e) $dc = $null; if ($e.OriginalSource -is [System.Windows.FrameworkElement]) { $dc = $e.OriginalSource.DataContext }; if ($dc -is [FileItem] -and -not $dc.IsDir) { Open-Item $dc } })
  $lv.Add_ContextMenuOpening({ param($s, $e) $script:colActive = $s; $s.ContextMenu = (Build-Menu) })
  Wire-Drag $lv
  [void]$uiColStack.Children.Add($b)
  return $lv
}
function Preview-Column($it) {
  $b = New-Object System.Windows.Controls.Border; $b.Width = 300; $b.Padding = New-Object System.Windows.Thickness(22, 26, 22, 18)
  $sp = New-Object System.Windows.Controls.StackPanel; $sp.HorizontalAlignment = 'Center'
  $im = New-Object System.Windows.Controls.Image; $im.Width = 190; $im.Height = 190; $im.Stretch = 'Uniform'; $im.Source = $it.Icon; [System.Windows.Media.RenderOptions]::SetBitmapScalingMode($im, 'Fant')
  if ($imgExt -contains $it.Ext -and $it.Size -lt 30MB) {
    try { $bi = New-Object System.Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.UriSource = [Uri]$it.FullPath; $bi.DecodePixelWidth = 420; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze(); $im.Source = $bi } catch {}
  }
  $nm = New-Object System.Windows.Controls.TextBlock; $nm.Text = $it.Name; $nm.FontWeight = 'SemiBold'; $nm.FontSize = 14; $nm.TextWrapping = 'Wrap'; $nm.TextAlignment = 'Center'; $nm.Margin = New-Object System.Windows.Thickness(0, 14, 0, 2); $nm.Foreground = New-Brush '#FFFFFFFF'
  $kd = New-Object System.Windows.Controls.TextBlock; $kd.Text = "$($it.Kind) - $($it.SizeText)"; $kd.TextAlignment = 'Center'; $kd.Foreground = New-Brush '#FF9A9AA2'; $kd.FontSize = 12
  $inf = New-Object System.Windows.Controls.TextBlock; $inf.Text = "Modified`n$($it.Modified)"; $inf.TextAlignment = 'Center'; $inf.Foreground = New-Brush '#FFB6B6BE'; $inf.FontSize = 12; $inf.Margin = New-Object System.Windows.Thickness(0, 16, 0, 0)
  $open = New-Object System.Windows.Controls.Button; $open.Content = 'Open'; $open.Margin = New-Object System.Windows.Thickness(0, 18, 0, 0); $open.Padding = New-Object System.Windows.Thickness(22, 5, 22, 5); $open.HorizontalAlignment = 'Center'
  $open.Add_Click({ Open-Item $it }.GetNewClosure())
  foreach ($c in $im, $nm, $kd, $inf, $open) { [void]$sp.Children.Add($c) }
  $b.Child = $sp; [void]$uiColStack.Children.Add($b)
}
function Column-Selected($lv) {
  # drop everything to the right of this column, then add the next column (folder contents) or a preview (file)
  $idx = -1; for ($i = 0; $i -lt $uiColStack.Children.Count; $i++) { if ($uiColStack.Children[$i].Child -eq $lv) { $idx = $i; break } }
  if ($idx -lt 0) { return }
  if ($uiColStack.Children.Count -gt $idx + 1) { $uiColStack.Children.RemoveRange($idx + 1, $uiColStack.Children.Count - $idx - 1) }
  $sel = @($lv.SelectedItems)
  if ($sel.Count -eq 1) {
    $it = $sel[0]
    $uiPathText.Text = $it.FullPath
    if ($it.IsDir) {
      $kids = Read-Items $it.FullPath
      if ($null -ne $kids) { $next = Add-Column $kids; $uiCountText.Text = "$(@($kids).Count) item$(if (@($kids).Count -ne 1) { 's' })" }
    } else { Preview-Column $it; $uiCountText.Text = $it.SizeText }
  } else {
    $uiPathText.Text = $script:cwd; $uiCountText.Text = "$($sel.Count) selected"
  }
  Scroll-ColsRight
}
function Build-Columns($items, $chain) {
  $uiColStack.Children.Clear(); $script:colActive = $null
  $root = Add-Column $items; $script:colActive = $root
  $uiEmpty.Visibility = $(if (@($items).Count -eq 0) { 'Visible' } else { 'Collapsed' })
  $uiPathText.Text = $script:cwd
  foreach ($p in @($chain)) {
    $lists = @(Column-Lists); $cur = $lists[$lists.Count - 1]
    $hit = @($cur.ItemsSource | Where-Object { $_.FullPath -eq $p })
    if ($hit.Count -eq 0) { break }
    $cur.SelectedItem = $hit[0]; $script:colActive = $cur
  }
}
function Col-Move([string]$dir) {
  $lists = @(Column-Lists); if ($lists.Count -eq 0) { return }
  $cur = if ($script:colActive) { $script:colActive } else { $lists[0] }
  $i = [Array]::IndexOf($lists, $cur); if ($i -lt 0) { $i = 0; $cur = $lists[0] }
  $target = $null
  if ($dir -eq 'Right') {
    if ($i + 1 -lt $lists.Count) { $target = $lists[$i + 1]; if ($target.SelectedIndex -lt 0 -and $target.Items.Count -gt 0) { $target.SelectedIndex = 0 } }
  } elseif ($i -gt 0) { $target = $lists[$i - 1] }
  if ($target -and $target.SelectedIndex -ge 0) {
    $script:colActive = $target; $target.UpdateLayout()
    $c = $target.ItemContainerGenerator.ContainerFromIndex($target.SelectedIndex); if ($c) { $c.Focus() | Out-Null } else { $target.Focus() | Out-Null }
  }
}

# ---------- sidebar ----------
$script:sideItems = @()
function Add-SideHeader($text) {
  $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $text; $t.FontSize = 11; $t.FontWeight = 'SemiBold'; $t.Foreground = New-Brush '#FF8A8A92'; $t.Margin = New-Object System.Windows.Thickness(8, 14, 0, 4)
  [void]$uiSide.Children.Add($t)
}
function Add-SideItem($name, $path, $glyph) {
  $b = New-Object System.Windows.Controls.Border; $b.CornerRadius = New-Object System.Windows.CornerRadius(7); $b.Padding = New-Object System.Windows.Thickness(8, 5, 8, 5); $b.Cursor = [System.Windows.Input.Cursors]::Hand; $b.Background = New-Brush '#00000000'
  $sp = New-Object System.Windows.Controls.StackPanel; $sp.Orientation = 'Horizontal'
  $g = New-Object System.Windows.Controls.TextBlock; $g.Text = [string][char]$glyph; $g.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets'); $g.FontSize = 15; $g.Foreground = New-Brush '#FF4DA3FF'; $g.Width = 24; $g.VerticalAlignment = 'Center'
  $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $name; $t.Foreground = New-Brush '#FFE4E4E8'; $t.VerticalAlignment = 'Center'; $t.FontSize = 13
  [void]$sp.Children.Add($g); [void]$sp.Children.Add($t); $b.Child = $sp; $b.Tag = $path
  $b.Add_MouseEnter({ param($s, $e) if ($s.Tag -ne $script:cwd) { $s.Background = New-Brush '#14FFFFFF' } })
  $b.Add_MouseLeave({ param($s, $e) if ($s.Tag -ne $script:cwd) { $s.Background = New-Brush '#00000000' } })
  $b.Add_MouseLeftButtonUp({ param($s, $e) Go-To $s.Tag })
  $b.AllowDrop = $true
  $b.Add_DragOver({ param($s, $e) $e.Effects = Drop-Effect $e $s.Tag; $e.Handled = $true })
  $b.Add_DragEnter({ param($s, $e) if ((Drop-Effect $e $s.Tag) -ne [System.Windows.DragDropEffects]::None) { $s.Background = New-Brush '#553D8BFF' } })
  $b.Add_DragLeave({ param($s, $e) Highlight-Side })
  $b.Add_Drop({ param($s, $e) Highlight-Side; Do-Drop $e $s.Tag; $e.Handled = $true })
  [void]$uiSide.Children.Add($b); $script:sideItems += $b
}
function Highlight-Side { foreach ($b in $script:sideItems) { $b.Background = New-Brush $(if ($b.Tag -eq $script:cwd) { '#33FFFFFF' } else { '#00000000' }) } }
Add-SideHeader 'Favorites'
Add-SideItem 'Home' $home_ 0xE80F
foreach ($f in @(@('Desktop', [Environment]::GetFolderPath('Desktop'), 0xE7F4), @('Documents', [Environment]::GetFolderPath('MyDocuments'), 0xE8A5), @('Downloads', (Join-Path $home_ 'Downloads'), 0xE896), @('Pictures', [Environment]::GetFolderPath('MyPictures'), 0xE91B), @('Music', [Environment]::GetFolderPath('MyMusic'), 0xE8D6), @('Videos', [Environment]::GetFolderPath('MyVideos'), 0xE714))) {
  if ($f[1] -and (Test-Path -LiteralPath $f[1])) { Add-SideItem $f[0] $f[1] $f[2] }
}
Add-SideHeader 'Locations'
Add-SideItem 'This PC' '::drives::' 0xE7F8
foreach ($d in [IO.DriveInfo]::GetDrives()) { if ($d.IsReady) { $lbl = if ($d.VolumeLabel) { $d.VolumeLabel } else { 'Local Disk' }; Add-SideItem "$lbl ($($d.Name.TrimEnd('\')))" $d.Name 0xEDA2 } }

# ---------- traffic lights ----------
function Add-Light($hex, $glyph, $action) {
  $b = New-Object System.Windows.Controls.Border; $b.Width = 13; $b.Height = 13; $b.CornerRadius = New-Object System.Windows.CornerRadius(6.5); $b.Margin = New-Object System.Windows.Thickness(0, 0, 8, 0)
  $b.Background = New-Brush $hex; $b.BorderBrush = New-Brush '#33000000'; $b.BorderThickness = New-Object System.Windows.Thickness(0.7); $b.Cursor = [System.Windows.Input.Cursors]::Arrow
  $t = New-Object System.Windows.Controls.TextBlock; $t.Text = $glyph; $t.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets'); $t.FontSize = 7.5; $t.FontWeight = 'Bold'
  $t.Foreground = New-Brush '#CC3A1F1F'; $t.HorizontalAlignment = 'Center'; $t.VerticalAlignment = 'Center'; $t.Visibility = 'Hidden'; $b.Child = $t; $b.Tag = $action
  $b.Add_MouseLeftButtonUp({ param($s, $e) & $s.Tag })
  [void]$uiLights.Children.Add($b)
}
Add-Light '#FFFF5F57' ([string][char]0xE8BB) { $win.Close() }
Add-Light '#FFFEBC2E' ([string][char]0xE921) { $win.WindowState = 'Minimized' }
Add-Light '#FF28C840' ([string][char]0xE922) { $win.WindowState = $(if ($win.WindowState -eq 'Maximized') { 'Normal' } else { 'Maximized' }) }
$uiLights.Add_MouseEnter({ foreach ($c in $uiLights.Children) { $c.Child.Visibility = 'Visible' } })
$uiLights.Add_MouseLeave({ foreach ($c in $uiLights.Children) { $c.Child.Visibility = 'Hidden' } })
$win.Add_Deactivated({ foreach ($c in $uiLights.Children) { $c.Background = New-Brush '#FF5A5A60' } })
$win.Add_Activated({ $cols = '#FFFF5F57', '#FFFEBC2E', '#FF28C840'; for ($i = 0; $i -lt 3; $i++) { $uiLights.Children[$i].Background = New-Brush $cols[$i] } })

# ---------- tabs ----------
$script:tabs = New-Object System.Collections.ArrayList; $script:tabIdx = 0
[void]$script:tabs.Add(@{ cwd = $null; back = $script:back; fwd = $script:fwd; view = $script:view })
function Save-Tab { if ($script:tabs.Count -eq 0) { return }; $t = $script:tabs[$script:tabIdx]; $t.cwd = $script:cwd; $t.back = $script:back; $t.fwd = $script:fwd; $t.view = $script:view }
function Tab-Label($p) { if ($p -eq '::drives::') { return 'This PC' }; if (-not $p) { return 'New Tab' }; $l = Split-Path $p -Leaf; if ($l) { $l } else { $p } }
function Load-Tab([int]$i) {
  $script:tabIdx = $i; $t = $script:tabs[$i]
  $script:back = $t.back; $script:fwd = $t.fwd; $script:cwd = $null; $script:colActive = $null
  $target = $t.cwd; $v = $t.view
  Set-View $v
  Go-To $(if ($target) { $target } else { $home_ }) $false
  if (-not $script:cwd) { Go-To $home_ $false }
  Render-Tabs; (Active-View).Focus() | Out-Null
}
function Select-Tab([int]$i) { if ($i -eq $script:tabIdx -or $i -lt 0 -or $i -ge $script:tabs.Count) { return }; Save-Tab; Load-Tab $i }
function New-Tab([string]$path) {
  Save-Tab
  if (-not $path) { $path = $script:cwd }
  [void]$script:tabs.Add(@{ cwd = $path; back = (New-Object System.Collections.Stack); fwd = (New-Object System.Collections.Stack); view = $script:view })
  Load-Tab ($script:tabs.Count - 1)
}
function Close-Tab([int]$i) {
  if ($script:tabs.Count -le 1) { $win.Close(); return }
  if ($i -eq $script:tabIdx) {
    $script:tabs.RemoveAt($i); Load-Tab ([Math]::Min($i, $script:tabs.Count - 1))
  } else {
    Save-Tab; $script:tabs.RemoveAt($i); if ($script:tabIdx -gt $i) { $script:tabIdx-- }; Render-Tabs
  }
}
function Render-Tabs {
  Save-Tab
  $uiTabBar.Children.Clear()
  $uiTabRow.Visibility = $(if ($script:tabs.Count -gt 1) { 'Visible' } else { 'Collapsed' })
  for ($i = 0; $i -lt $script:tabs.Count; $i++) {
    $on = ($i -eq $script:tabIdx)
    $b = New-Object System.Windows.Controls.Border; $b.Width = 168; $b.Height = 25; $b.Margin = New-Object System.Windows.Thickness(0, 0, 4, 0); $b.CornerRadius = New-Object System.Windows.CornerRadius(7)
    $b.Background = New-Brush $(if ($on) { '#44FFFFFF' } else { '#00000000' }); $b.Tag = $i
    $g = New-Object System.Windows.Controls.Grid
    $tx = New-Object System.Windows.Controls.TextBlock; $tx.Text = (Tab-Label $script:tabs[$i].cwd); $tx.Margin = New-Object System.Windows.Thickness(11, 0, 26, 0); $tx.VerticalAlignment = 'Center'; $tx.FontSize = 12; $tx.TextTrimming = 'CharacterEllipsis'
    $tx.Foreground = New-Brush $(if ($on) { '#FFFFFFFF' } else { '#FFA6A6AE' })
    $x = New-Object System.Windows.Controls.TextBlock; $x.Text = [string][char]0xE711; $x.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets'); $x.FontSize = 9; $x.Foreground = New-Brush '#FFB0B0B8'
    $x.HorizontalAlignment = 'Right'; $x.VerticalAlignment = 'Center'; $x.Margin = New-Object System.Windows.Thickness(0, 0, 9, 0); $x.Tag = $i; $x.Cursor = [System.Windows.Input.Cursors]::Hand
    $x.Add_MouseLeftButtonUp({ param($s, $e) $e.Handled = $true; Close-Tab ([int]$s.Tag) })
    [void]$g.Children.Add($tx); [void]$g.Children.Add($x); $b.Child = $g
    $b.Add_MouseLeftButtonUp({ param($s, $e) Select-Tab ([int]$s.Tag) })
    $b.Add_MouseDown({ param($s, $e) if ($e.ChangedButton -eq 'Middle') { $e.Handled = $true; Close-Tab ([int]$s.Tag) } })
    if (-not $on) { $b.Add_MouseEnter({ param($s, $e) $s.Background = New-Brush '#18FFFFFF' }); $b.Add_MouseLeave({ param($s, $e) $s.Background = New-Brush '#00000000' }) }
    $b.AllowDrop = $true
    $b.Add_DragOver({ param($s, $e) $e.Effects = Drop-Effect $e $script:tabs[[int]$s.Tag].cwd; $e.Handled = $true })
    $b.Add_Drop({ param($s, $e) Do-Drop $e $script:tabs[[int]$s.Tag].cwd; $e.Handled = $true })
    [void]$uiTabBar.Children.Add($b)
  }
  $p = New-Object System.Windows.Controls.TextBlock; $p.Text = [string][char]0xE710; $p.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe MDL2 Assets'); $p.FontSize = 12; $p.Foreground = New-Brush '#FFB0B0B8'
  $p.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0); $p.VerticalAlignment = 'Center'; $p.Cursor = [System.Windows.Input.Cursors]::Hand; $p.ToolTip = 'New Tab (Ctrl+T)'
  $p.Add_MouseLeftButtonUp({ New-Tab $script:cwd })
  [void]$uiTabBar.Children.Add($p)
}
# ---------- views ----------
function Set-View($v) {
  $script:view = $v
  $uiIconView.Visibility = $(if ($v -eq 'icons') { 'Visible' } else { 'Collapsed' }); $uiListPane.Visibility = $(if ($v -eq 'list') { 'Visible' } else { 'Collapsed' }); $uiColScroll.Visibility = $(if ($v -eq 'columns') { 'Visible' } else { 'Collapsed' })
  $uiBtnIcons.Background = New-Brush $(if ($v -eq 'icons') { '#33FFFFFF' } else { '#00000000' }); $uiBtnList.Background = New-Brush $(if ($v -eq 'list') { '#33FFFFFF' } else { '#00000000' }); $uiBtnCols.Background = New-Brush $(if ($v -eq 'columns') { '#33FFFFFF' } else { '#00000000' })
  if ($script:cwd) { Show-Items }
  Save-Tab
}
function Active-View { if ($script:view -eq 'icons') { $uiIconView } elseif ($script:view -eq 'columns') { if ($script:colActive) { $script:colActive } else { $uiColScroll } } else { $uiRowView } }
function Selected { $v = Active-View; if ($v -is [System.Windows.Controls.ListView]) { @($v.SelectedItems) | ForEach-Object { $_ } } }

# ---------- actions ----------
function Open-Item($it) {
  if (-not $it) { return }
  if ($it.IsDir) { Go-To $it.FullPath } else { try { Start-Process -FilePath $it.FullPath } catch { [System.Windows.MessageBox]::Show("Can't open $($it.Name).", 'Pulse Files') | Out-Null } }
}
function Ask-Text($title, $default) {
  $w = New-Object System.Windows.Window; $w.Title = $title; $w.Width = 380; $w.SizeToContent = 'Height'; $w.WindowStartupLocation = 'CenterOwner'; $w.Owner = $win; $w.ResizeMode = 'NoResize'
  $w.WindowStyle = 'None'; $w.Background = New-Brush '#FF2C2C31'; $w.BorderBrush = New-Brush '#55FFFFFF'; $w.BorderThickness = New-Object System.Windows.Thickness(1); $w.ShowInTaskbar = $false
  $sp = New-Object System.Windows.Controls.StackPanel; $sp.Margin = New-Object System.Windows.Thickness(18)
  $l = New-Object System.Windows.Controls.TextBlock; $l.Text = $title; $l.Foreground = New-Brush '#FFFFFFFF'; $l.FontSize = 14; $l.FontWeight = 'SemiBold'; $l.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
  $tb = New-Object System.Windows.Controls.TextBox; $tb.Text = $default; $tb.Padding = New-Object System.Windows.Thickness(8, 6, 8, 6); $tb.Background = New-Brush '#FF3A3A40'; $tb.Foreground = New-Brush '#FFFFFFFF'; $tb.BorderBrush = New-Brush '#FF0A84FF'; $tb.CaretBrush = New-Brush '#FFFFFFFF'; $tb.FontSize = 13
  $row = New-Object System.Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'; $row.HorizontalAlignment = 'Right'; $row.Margin = New-Object System.Windows.Thickness(0, 14, 0, 0)
  $ok = New-Object System.Windows.Controls.Button; $ok.Content = 'OK'; $ok.Width = 80; $ok.Padding = New-Object System.Windows.Thickness(0, 5, 0, 5); $ok.IsDefault = $true; $ok.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)
  $cn = New-Object System.Windows.Controls.Button; $cn.Content = 'Cancel'; $cn.Width = 80; $cn.Padding = New-Object System.Windows.Thickness(0, 5, 0, 5); $cn.IsCancel = $true
  [void]$row.Children.Add($cn); [void]$row.Children.Add($ok); [void]$sp.Children.Add($l); [void]$sp.Children.Add($tb); [void]$sp.Children.Add($row); $w.Content = $sp
  $script:dlgResult = $null
  $ok.Add_Click({ $script:dlgResult = $tb.Text; $w.Close() }.GetNewClosure())
  $w.Add_ContentRendered({ $tb.Focus() | Out-Null; $dot = $tb.Text.LastIndexOf('.'); if ($dot -gt 0) { $tb.Select(0, $dot) } else { $tb.SelectAll() } }.GetNewClosure())
  [void]$w.ShowDialog(); return $script:dlgResult
}
function Do-Rename {
  $s = @(Selected); if ($s.Count -ne 1) { return }; $it = $s[0]
  $new = Ask-Text 'Rename' $it.Name
  if ($new -and $new -ne $it.Name -and $new -notmatch '[\\/:*?"<>|]') {
    try { Rename-Item -LiteralPath $it.FullPath -NewName $new -ErrorAction Stop; Go-To $script:cwd $false } catch { [System.Windows.MessageBox]::Show("Couldn't rename.`n$($_.Exception.Message)", 'Pulse Files') | Out-Null }
  }
}
function Do-NewFolder {
  if (-not $script:cwd -or $script:cwd -eq '::drives::') { return }
  $name = 'untitled folder'; $i = 2
  while (Test-Path -LiteralPath (Join-Path $script:cwd $name)) { $name = "untitled folder $i"; $i++ }
  $n = Ask-Text 'New Folder' $name
  if ($n -and $n -notmatch '[\\/:*?"<>|]') { try { New-Item -ItemType Directory -Path (Join-Path $script:cwd $n) -ErrorAction Stop | Out-Null; Go-To $script:cwd $false } catch { [System.Windows.MessageBox]::Show("Couldn't create the folder.`n$($_.Exception.Message)", 'Pulse Files') | Out-Null } }
}
function Do-Trash {
  $s = @(Selected); if ($s.Count -eq 0) { return }
  foreach ($it in $s) {
    try {
      if ($it.IsDir) { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($it.FullPath, 'OnlyErrorDialogs', 'SendToRecycleBin') }
      else { [Microsoft.VisualBasic.FileIO.FileSystem]::DeleteFile($it.FullPath, 'OnlyErrorDialogs', 'SendToRecycleBin') }
    } catch {}
  }
  Go-To $script:cwd $false
}
function Do-Copy([bool]$cut) { $s = @(Selected); if ($s.Count -eq 0) { return }; $script:clip = @{ paths = @($s | ForEach-Object { $_.FullPath }); cut = $cut } }
function Transfer-Items($paths, [string]$destDir, [bool]$copy) {
  if (-not $destDir -or $destDir -eq '::drives::') { return }
  foreach ($p in @($paths)) {
    if (-not (Test-Path -LiteralPath $p)) { continue }
    $dest = Join-Path $destDir (Split-Path $p -Leaf)
    if ($dest -eq $p) {
      if (-not $copy) { continue }
      $base = [IO.Path]::GetFileNameWithoutExtension($p); $ext = [IO.Path]::GetExtension($p); $k = 2
      do { $dest = Join-Path $destDir "$base copy$(if ($k -gt 2) { " $k" })$ext"; $k++ } while (Test-Path -LiteralPath $dest)
    }
    try {
      $isDir = Test-Path -LiteralPath $p -PathType Container
      if (-not $copy) { if ($isDir) { [Microsoft.VisualBasic.FileIO.FileSystem]::MoveDirectory($p, $dest, 'AllDialogs') } else { [Microsoft.VisualBasic.FileIO.FileSystem]::MoveFile($p, $dest, 'AllDialogs') } }
      else { if ($isDir) { [Microsoft.VisualBasic.FileIO.FileSystem]::CopyDirectory($p, $dest, 'AllDialogs') } else { [Microsoft.VisualBasic.FileIO.FileSystem]::CopyFile($p, $dest, 'AllDialogs') } }
    } catch {}
  }
}
function Do-Paste {
  if (-not $script:cwd -or $script:cwd -eq '::drives::' -or $script:clip.paths.Count -eq 0) { return }
  Transfer-Items $script:clip.paths $script:cwd (-not $script:clip.cut)
  if ($script:clip.cut) { $script:clip = @{ paths = @(); cut = $false } }
  Go-To $script:cwd $false
}

# ---------- drag and drop ----------
# What would a drop do? 'None' | 'Copy' | 'Move'. Same drive moves, other drives copy, Ctrl forces a copy.
function Drop-Plan($paths, [string]$dest, [bool]$ctrl) {
  $paths = @($paths | Where-Object { $_ })
  if (-not $dest -or $dest -eq '::drives::' -or $paths.Count -eq 0 -or -not (Test-Path -LiteralPath $dest -PathType Container)) { return 'None' }
  $d = $dest.TrimEnd('\')
  foreach ($p in $paths) {
    $s = $p.TrimEnd('\')
    if ($d -ieq $s -or $d.StartsWith($s + '\', [StringComparison]::OrdinalIgnoreCase)) { return 'None' }   # a folder into itself
  }
  $sameDrive = ([IO.Path]::GetPathRoot($paths[0]) -ieq [IO.Path]::GetPathRoot($dest))
  if ($ctrl -or -not $sameDrive) { return 'Copy' }
  $allHere = $true; foreach ($p in $paths) { if ((Split-Path $p -Parent).TrimEnd('\') -ine $d) { $allHere = $false } }
  if ($allHere) { return 'None' }
  return 'Move'
}
function Item-Under($e) {
  $o = $e.OriginalSource
  while ($o -is [System.Windows.Media.Visual] -and $o -isnot [System.Windows.Controls.ListViewItem]) { $o = [System.Windows.Media.VisualTreeHelper]::GetParent($o) }
  if ($o -is [System.Windows.Controls.ListViewItem]) { return $o.DataContext }
  return $null
}
function Drop-Paths($e) { if ($e.Data.GetDataPresent([System.Windows.DataFormats]::FileDrop)) { return @($e.Data.GetData([System.Windows.DataFormats]::FileDrop)) } return @() }
function Drop-Effect($e, [string]$dest) {
  $plan = Drop-Plan (Drop-Paths $e) $dest (([int]$e.KeyStates -band 8) -ne 0)
  if ($plan -eq 'Copy') { return [System.Windows.DragDropEffects]::Copy } elseif ($plan -eq 'Move') { return [System.Windows.DragDropEffects]::Move } else { return [System.Windows.DragDropEffects]::None }
}
function Do-Drop($e, [string]$dest) {
  $eff = Drop-Effect $e $dest
  if ($eff -eq [System.Windows.DragDropEffects]::None) { return }
  Transfer-Items (Drop-Paths $e) $dest ($eff -eq [System.Windows.DragDropEffects]::Copy)
  Go-To $script:cwd $false
}
function Drop-Dest($lv, $e) {
  $it = Item-Under $e
  if ($it -and $it.IsDir) { return $it.FullPath }
  if ($script:view -eq 'columns') { $items = @($lv.ItemsSource); if ($items.Count -gt 0) { return (Split-Path $items[0].FullPath -Parent) } }
  return $script:cwd
}
function Wire-Drag($lv) {
  $lv.AllowDrop = $true
  $lv.Add_PreviewMouseLeftButtonDown({ param($s, $e)
    $script:dragStart = $e.GetPosition($s); $it = Item-Under $e; $script:dragSel = @()
    if ($it) { $script:dragSel = $(if (@($s.SelectedItems) -contains $it) { @($s.SelectedItems) } else { @($it) }) }
  })
  $lv.Add_PreviewMouseLeftButtonUp({ $script:dragSel = @() })
  $lv.Add_PreviewMouseMove({ param($s, $e)
    if ($e.LeftButton -ne 'Pressed' -or @($script:dragSel).Count -eq 0) { return }
    $p = $e.GetPosition($s)
    if ([Math]::Abs($p.X - $script:dragStart.X) -lt [System.Windows.SystemParameters]::MinimumHorizontalDragDistance -and [Math]::Abs($p.Y - $script:dragStart.Y) -lt [System.Windows.SystemParameters]::MinimumVerticalDragDistance) { return }
    $paths = [string[]]@($script:dragSel | Where-Object { -not $_.IsDrive } | ForEach-Object { $_.FullPath }); $script:dragSel = @()
    if ($paths.Count -eq 0) { return }
    $d = New-Object System.Windows.DataObject; $d.SetData([System.Windows.DataFormats]::FileDrop, $paths)
    [void][System.Windows.DragDrop]::DoDragDrop($s, $d, ([System.Windows.DragDropEffects]::Copy -bor [System.Windows.DragDropEffects]::Move))
  })
  $lv.Add_DragOver({ param($s, $e) $e.Effects = Drop-Effect $e (Drop-Dest $s $e); $e.Handled = $true })
  $lv.Add_Drop({ param($s, $e) Do-Drop $e (Drop-Dest $s $e); $e.Handled = $true })
}
function Quick-Look {
  $s = @(Selected); if ($s.Count -eq 0) { return }; $it = $s[0]
  $w = New-Object System.Windows.Window; $w.WindowStyle = 'None'; $w.ResizeMode = 'NoResize'; $w.ShowInTaskbar = $false; $w.Owner = $win; $w.WindowStartupLocation = 'CenterOwner'
  $w.Background = New-Brush '#F0202024'; $w.BorderBrush = New-Brush '#55FFFFFF'; $w.BorderThickness = New-Object System.Windows.Thickness(1); $w.Width = 760; $w.Height = 560
  $g = New-Object System.Windows.Controls.Grid
  $name = New-Object System.Windows.Controls.TextBlock; $name.Text = $it.Name; $name.Foreground = New-Brush '#FFFFFFFF'; $name.FontWeight = 'SemiBold'; $name.FontSize = 14; $name.HorizontalAlignment = 'Center'; $name.VerticalAlignment = 'Top'; $name.Margin = New-Object System.Windows.Thickness(0, 12, 0, 0)
  $shown = $false
  if (-not $it.IsDir -and $imgExt -contains $it.Ext) {
    try { $bi = New-Object System.Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.UriSource = [Uri]$it.FullPath; $bi.DecodePixelWidth = 1400; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze()
      $im = New-Object System.Windows.Controls.Image; $im.Source = $bi; $im.Stretch = 'Uniform'; $im.Margin = New-Object System.Windows.Thickness(20, 44, 20, 20); [void]$g.Children.Add($im); $shown = $true } catch {}
  } elseif (-not $it.IsDir -and $textExt -contains $it.Ext -and $it.Size -lt 2MB) {
    try { $txt = (Get-Content -LiteralPath $it.FullPath -TotalCount 120 -ErrorAction Stop) -join "`n"
      $tb = New-Object System.Windows.Controls.TextBox; $tb.Text = $txt; $tb.IsReadOnly = $true; $tb.Background = New-Brush '#00000000'; $tb.BorderThickness = New-Object System.Windows.Thickness(0); $tb.Foreground = New-Brush '#FFDCDCE0'
      $tb.FontFamily = New-Object System.Windows.Media.FontFamily('Cascadia Mono, Consolas'); $tb.FontSize = 12.5; $tb.Margin = New-Object System.Windows.Thickness(24, 46, 24, 20); $tb.VerticalScrollBarVisibility = 'Auto'; [void]$g.Children.Add($tb); $shown = $true } catch {}
  }
  if (-not $shown) {
    $sp = New-Object System.Windows.Controls.StackPanel; $sp.HorizontalAlignment = 'Center'; $sp.VerticalAlignment = 'Center'
    $im = New-Object System.Windows.Controls.Image; $im.Source = $it.Icon; $im.Width = 200; $im.Height = 200
    $info = New-Object System.Windows.Controls.TextBlock; $info.Text = "$($it.Kind)`n$($it.SizeText)`nModified $($it.Modified)"; $info.Foreground = New-Brush '#FFB0B0B8'; $info.TextAlignment = 'Center'; $info.Margin = New-Object System.Windows.Thickness(0, 12, 0, 0); $info.FontSize = 13
    [void]$sp.Children.Add($im); [void]$sp.Children.Add($info); [void]$g.Children.Add($sp)
  }
  [void]$g.Children.Add($name); $w.Content = $g
  $w.Add_KeyDown({ param($s, $e) if ($e.Key -in 'Space', 'Escape', 'Return') { $s.Close() } }.GetNewClosure())
  $w.Add_MouseLeftButtonUp({ param($s, $e) $s.Close() }.GetNewClosure())
  [void]$w.ShowDialog()
}

function Build-Menu {
  $m = New-Object System.Windows.Controls.ContextMenu
  $sel = @(Selected)
  $add = { param($text, $fn, $enabled) $mi = New-Object System.Windows.Controls.MenuItem; $mi.Header = $text; $mi.IsEnabled = $enabled; $mi.Add_Click($fn); [void]$m.Items.Add($mi) }
  if ($sel.Count -ge 1) {
    & $add 'Open' { Open-Item (@(Selected))[0] } $true
    & $add 'Quick Look' { Quick-Look } $true
    if ($sel.Count -eq 1 -and $sel[0].IsDir) { & $add 'Open in New Tab' { New-Tab ((@(Selected))[0].FullPath) } $true }
    [void]$m.Items.Add((New-Object System.Windows.Controls.Separator))
    & $add 'Rename' { Do-Rename } ($sel.Count -eq 1)
    & $add 'Copy' { Do-Copy $false } $true
    & $add 'Cut' { Do-Copy $true } $true
    & $add 'Move to Recycle Bin' { Do-Trash } $true
    [void]$m.Items.Add((New-Object System.Windows.Controls.Separator))
  }
  & $add 'Paste' { Do-Paste } ($script:clip.paths.Count -gt 0)
  & $add 'New Folder' { Do-NewFolder } $true
  & $add $(if ($script:showHidden) { 'Hide Hidden Files' } else { 'Show Hidden Files' }) { $script:showHidden = -not $script:showHidden; Go-To $script:cwd $false } $true
  return $m
}

# ---------- wire up ----------
$uiBtnBack.Add_Click({ Nav-Back }); $uiBtnFwd.Add_Click({ Nav-Fwd }); $uiBtnNew.Add_Click({ Do-NewFolder })
$uiBtnIcons.Add_Click({ Set-View 'icons' }); $uiBtnList.Add_Click({ Set-View 'list' }); $uiBtnCols.Add_Click({ Set-View 'columns' })
foreach ($lv in $uiIconView, $uiRowView) {
  Wire-Drag $lv
  $lv.Add_PreviewMouseDown({ param($s, $e) if ($e.ChangedButton -eq 'Middle' -and $e.OriginalSource -is [System.Windows.FrameworkElement] -and $e.OriginalSource.DataContext -is [FileItem] -and $e.OriginalSource.DataContext.IsDir) { New-Tab $e.OriginalSource.DataContext.FullPath; $e.Handled = $true } })
  $lv.Add_MouseDoubleClick({ param($s, $e) $dc = $null; if ($e.OriginalSource -is [System.Windows.FrameworkElement]) { $dc = $e.OriginalSource.DataContext }; if ($dc -is [FileItem]) { Open-Item $dc } })
  $lv.Add_ContextMenuOpening({ param($s, $e) $s.ContextMenu = (Build-Menu) })
  $lv.Add_PreviewMouseLeftButtonDown({ param($s, $e) $dc = $null; if ($e.OriginalSource -is [System.Windows.FrameworkElement]) { $dc = $e.OriginalSource.DataContext }; if ($dc -isnot [FileItem]) { $s.UnselectAll() } })
}
$uiSearch.Add_TextChanged({ $uiSearchHint.Visibility = $(if ($uiSearch.Text) { 'Collapsed' } else { 'Visible' }); Show-Items })
$win.Add_PreviewKeyDown({
  param($s, $e)
  $k = if ($e.Key -eq 'System') { $e.SystemKey } else { $e.Key }
  $ctrl = [System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control
  $alt = [System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Alt
  $shift = [System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Shift
  $typing = $uiSearch.IsKeyboardFocused
  if ($alt -and $k -eq 'Left') { Nav-Back; $e.Handled = $true; return }
  if ($alt -and $k -eq 'Right') { Nav-Fwd; $e.Handled = $true; return }
  if (($alt -or $ctrl) -and $k -eq 'Up') { Nav-Up; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'T') { New-Tab $script:cwd; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'W') { Close-Tab $script:tabIdx; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'Tab') { $n = $script:tabs.Count; if ($n -gt 1) { Select-Tab (($script:tabIdx + $(if ($shift) { $n - 1 } else { 1 })) % $n) }; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'F') { $uiSearch.Focus() | Out-Null; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'D1') { Set-View 'icons'; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'D2') { Set-View 'list'; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'D3') { Set-View 'columns'; $e.Handled = $true; return }
  if ($ctrl -and $shift -and $k -eq 'N') { Do-NewFolder; $e.Handled = $true; return }
  if ($ctrl -and $shift -and $k -eq 'OemPeriod') { $script:showHidden = -not $script:showHidden; Go-To $script:cwd $false; $e.Handled = $true; return }
  if ($typing) { if ($k -eq 'Escape') { $uiSearch.Text = ''; (Active-View).Focus() | Out-Null; $e.Handled = $true }; return }
  if ($ctrl -and $k -eq 'C') { Do-Copy $false; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'X') { Do-Copy $true; $e.Handled = $true; return }
  if ($ctrl -and $k -eq 'V') { Do-Paste; $e.Handled = $true; return }
  switch ($k) {
    'Right'  { if ($script:view -eq 'columns') { Col-Move 'Right'; $e.Handled = $true } }
    'Left'   { if ($script:view -eq 'columns') { Col-Move 'Left'; $e.Handled = $true } }
    'Back'   { Nav-Back; $e.Handled = $true }
    'Return' { $s2 = @(Selected); if ($s2.Count -ge 1) { Open-Item $s2[0] }; $e.Handled = $true }
    'F2'     { Do-Rename; $e.Handled = $true }
    'Delete' { Do-Trash; $e.Handled = $true }
    'Space'  { Quick-Look; $e.Handled = $true }
  }
})

# lazy thumbnails (images + exe icons), a few per tick so the window stays responsive
$tt = New-Object System.Windows.Threading.DispatcherTimer; $tt.Interval = [TimeSpan]::FromMilliseconds(30)
$tt.Add_Tick({
  for ($n = 0; $n -lt 3 -and $script:thumbQ.Count -gt 0; $n++) {
    $it = $script:thumbQ.Dequeue()
    try {
      if ($imgExt -contains $it.Ext) {
        $bi = New-Object System.Windows.Media.Imaging.BitmapImage; $bi.BeginInit(); $bi.UriSource = [Uri]$it.FullPath; $bi.DecodePixelWidth = 200; $bi.CacheOption = 'OnLoad'; $bi.EndInit(); $bi.Freeze(); $it.Icon = $bi
      } else {
        $h = [FmNative]::IconHandle($it.FullPath, 256)
        if ($h -ne [IntPtr]::Zero) { $src = [System.Windows.Interop.Imaging]::CreateBitmapSourceFromHIcon($h, [System.Windows.Int32Rect]::Empty, [System.Windows.Media.Imaging.BitmapSizeOptions]::FromEmptyOptions()); [FmNative]::DestroyIcon($h) | Out-Null; $src.Freeze(); $it.Icon = $src }
      }
    } catch {}
  }
})
$tt.Start()

Set-View $(if ($StartView -eq 'list') { 'list' } elseif ($StartView -eq 'columns') { 'columns' } else { 'icons' })
$start = if ($Path -and (Test-Path -LiteralPath $Path -PathType Container)) { (Resolve-Path -LiteralPath $Path).Path } else { $home_ }
$win.Add_Loaded({ Go-To $start $false; (Active-View).Focus() | Out-Null })

if ($Snapshot) {
  $win.Add_ContentRendered({
    $script:st = New-Object System.Windows.Threading.DispatcherTimer; $script:st.Interval = [TimeSpan]::FromMilliseconds(1500)
    $script:st.Add_Tick({
      $script:st.Stop()
      if ($script:view -eq 'columns') { $l0 = @(Column-Lists)[0]; if ($l0.Items.Count -gt 1) { $l0.SelectedIndex = 0; $l1 = @(Column-Lists); if ($l1.Count -gt 1 -and $l1[1].Items.Count -gt 3) { $l1[1].SelectedIndex = 3 } } }
      elseif ($script:all.Count -gt 2) { $uiIconView.SelectedIndex = 1 }
      if ($env:FM_SELFTEST) {
        $r = @(); $tmp = Join-Path $env:TEMP ("pulsednd" + [guid]::NewGuid().ToString('N').Substring(0, 6)); New-Item -ItemType Directory -Path "$tmp\sub", "$tmp\other" | Out-Null
        Set-Content "$tmp\a.txt" hi; Set-Content "$tmp\b.txt" yo
        $r += "plan move into sub: $(Drop-Plan @("$tmp\a.txt") "$tmp\sub" $false)"
        $r += "plan ctrl copy: $(Drop-Plan @("$tmp\a.txt") "$tmp\sub" $true)"
        $r += "plan same folder: $(Drop-Plan @("$tmp\a.txt") $tmp $false)"
        $r += "plan folder into itself: $(Drop-Plan @("$tmp\sub") "$tmp\sub" $false)"
        $r += "plan folder into child: $(Drop-Plan @($tmp) "$tmp\sub" $false)"
        $r += "plan other drive: $(Drop-Plan @("$tmp\a.txt") 'C:\Windows\Temp' $false)"
        $r += "plan drives root: $(Drop-Plan @("$tmp\a.txt") '::drives::' $false)"
        Transfer-Items @("$tmp\a.txt") "$tmp\sub" $false; $r += "moved a: src gone=$(-not (Test-Path "$tmp\a.txt")) dest=$(Test-Path "$tmp\sub\a.txt")"
        Transfer-Items @("$tmp\b.txt") "$tmp\sub" $true; $r += "copied b: src kept=$(Test-Path "$tmp\b.txt") dest=$(Test-Path "$tmp\sub\b.txt")"
        Transfer-Items @("$tmp\b.txt") $tmp $true; $r += "copy in place: $(Test-Path "$tmp\b copy.txt")"
        Transfer-Items @("$tmp\sub") "$tmp\other" $false; $r += "moved folder: $(Test-Path "$tmp\other\sub\a.txt")"
        Set-Content $env:FM_SELFTEST ($r -join "`n"); Remove-Item $tmp -Recurse -Force
      }
      if ($env:FM_SNAP_TABS) { New-Tab (Join-Path $home_ 'Downloads'); Select-Tab 0; New-Tab $script:cwd }
      $win.UpdateLayout()
      $rtb = New-Object System.Windows.Media.Imaging.RenderTargetBitmap([int]$win.ActualWidth, [int]$win.ActualHeight, 96, 96, [System.Windows.Media.PixelFormats]::Pbgra32)
      $rtb.Render($win.Content)
      $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
      $fs = [IO.File]::Create($Snapshot); $enc.Save($fs); $fs.Close(); $win.Close()
    }); $script:st.Start()
  })
}
[void]$win.ShowDialog()
