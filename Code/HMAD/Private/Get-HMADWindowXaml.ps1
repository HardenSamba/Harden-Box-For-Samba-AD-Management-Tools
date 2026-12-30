<#
    XAML of the window of Start-HMAD (Start-HMADWindow): its header (logo, domain, language, theme,
    About), the navigation bar on the left, the page of the tool shown on the right, the status bar.
    The buttons of the navigation bar and the pages are added by the code.
#>

function Get-HMADWindowXaml {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    @"
<Window xmlns='https://github.com/avaloniaui'
        xmlns:x='http://schemas.microsoft.com/winfx/2006/xaml'
        Title='HMAD'
        Width='1500' Height='880'
        MinWidth='1000' MinHeight='600'
        WindowStartupLocation='CenterScreen'
        Background='{DynamicResource BackgroundBrush}'
        Name='HMADWindow'>

$(Get-PSGPOWindowResourceXaml)

    <Grid RowDefinitions='Auto,*,Auto'>

        <!-- Header: logo, title, domain, language, theme, About -->
        <Border Grid.Row='0' Background='{DynamicResource HeaderBackgroundBrush}' BorderThickness='0,0,0,1'
                BorderBrush='{DynamicResource BorderBrush}' Padding='16,8'>
            <Grid ColumnDefinitions='Auto,Auto,*,Auto,Auto,Auto'>
                <Image Grid.Column='0' Name='hmadLogoImage' Width='32' Height='32' VerticalAlignment='Center' Margin='0,0,10,0'
                       RenderOptions.BitmapInterpolationMode='HighQuality'/>
                <TextBlock Grid.Column='1' Text='HMAD' FontSize='18' FontWeight='Bold' VerticalAlignment='Center'
                           Foreground='{DynamicResource HeaderTextBrush}'/>
                <TextBlock Grid.Column='2' Name='hmadDomainTextBlock' FontSize='14' VerticalAlignment='Center' Margin='12,2,16,0'
                           TextTrimming='CharacterEllipsis' Foreground='{DynamicResource SecondaryTextBrush}'/>
                <!-- An item for each language of the module, added by the code -->
                <ComboBox Grid.Column='3' Name='hmadLanguageComboBox' Height='34' Width='130' Margin='0,0,10,0' VerticalAlignment='Center'
                          ToolTip.Tip='Language of the interface: the tools open are read again'/>
                <Button Grid.Column='4' Name='hmadThemeButton' Height='34' Width='140' VerticalAlignment='Center'>
                    <StackPanel Orientation='Horizontal' Spacing='8'>
                        <PathIcon Name='hmadThemeIcon' Data='{StaticResource Icon.weather-moon}'/>
                        <TextBlock Name='hmadThemeText' Text='Dark mode' VerticalAlignment='Center'/>
                    </StackPanel>
                </Button>
                <Button Grid.Column='5' Name='hmadAboutButton' Height='34' Margin='10,0,0,0' VerticalAlignment='Center'>
                    <StackPanel Orientation='Horizontal' Spacing='8'>
                        <PathIcon Data='{StaticResource Icon.info}'/>
                        <TextBlock Text='About' VerticalAlignment='Center'/>
                    </StackPanel>
                </Button>
            </Grid>
        </Border>

        <Grid Grid.Row='1' ColumnDefinitions='Auto,*'>
            <!-- The tools, one button each -->
            <Border Grid.Column='0' Background='{DynamicResource SecondaryBackgroundBrush}' BorderThickness='0,0,1,0'
                    BorderBrush='{DynamicResource BorderBrush}'>
                <ListBox Name='hmadToolList' Width='236' Background='Transparent' Margin='0,8' SelectionMode='Single'/>
            </Border>

            <Grid Grid.Column='1' RowDefinitions='Auto,Auto,*'>
                <!-- The DNS partitions without a domain of reference: the command that sets it, optional -->
                <Border Grid.Row='0' Name='hmadDnsBanner' IsVisible='False' Margin='16,12,16,12' Padding='12,8'
                        CornerRadius='6' Background='{DynamicResource SecondaryBackgroundBrush}' BorderThickness='1' BorderBrush='#CA5010'>
                    <Grid ColumnDefinitions='Auto,*,Auto'>
                        <PathIcon Data='{StaticResource Icon.info}' Foreground='#CA5010' Margin='0,2,10,0' VerticalAlignment='Top'/>
                        <StackPanel Grid.Column='1' Spacing='6'>
                            <TextBlock Text='Recommended: repair the DNS partitions of the domain (optional)' FontWeight='SemiBold'
                                       TextWrapping='Wrap' Foreground='{DynamicResource TextBrush}'/>
                            <TextBlock Name='hmadDnsTextBlock' TextWrapping='Wrap' Foreground='{DynamicResource TextBrush}'/>
                            <SelectableTextBlock Name='hmadDnsCommandTextBlock' TextWrapping='Wrap' FontFamily='Cascadia Mono,Consolas,DejaVu Sans Mono,monospace'
                                                 Foreground='{DynamicResource TextBrush}'/>
                        </StackPanel>
                        <StackPanel Grid.Column='2' Spacing='6' Margin='16,0,0,0' VerticalAlignment='Center'>
                            <Button Name='hmadDnsCopyButton' Content='Copy the command' HorizontalAlignment='Stretch' HorizontalContentAlignment='Center'/>
                            <Button Name='hmadDnsLaterButton' Content='Later' HorizontalAlignment='Stretch' HorizontalContentAlignment='Center'/>
                            <Button Name='hmadDnsNeverButton' Content='Do not recommend again' HorizontalAlignment='Stretch' HorizontalContentAlignment='Center'/>
                        </StackPanel>
                    </Grid>
                </Border>
                <!-- The pages of the tool shown, when it has several -->
                <Border Grid.Row='1' Name='hmadPageBar' IsVisible='False' Padding='16,8' BorderThickness='0,0,0,1'
                        BorderBrush='{DynamicResource BorderBrush}'>
                    <StackPanel Name='hmadPagePanel' Orientation='Horizontal' Spacing='8'/>
                </Border>
                <!-- The pages opened, the one shown alone visible -->
                <Panel Grid.Row='2' Name='hmadPageHost'/>
            </Grid>
        </Grid>

        <!-- Status bar: the one of the page shown -->
        <Border Grid.Row='2' Background='{DynamicResource HeaderBackgroundBrush}'
                BorderThickness='0,1,0,0' BorderBrush='{DynamicResource BorderBrush}' Padding='16,6'>
            <ItemsControl Name='hmadStatusList'>
                <ItemsControl.ItemsPanel>
                    <ItemsPanelTemplate>
                        <WrapPanel Orientation='Horizontal'/>
                    </ItemsPanelTemplate>
                </ItemsControl.ItemsPanel>
                <ItemsControl.ItemTemplate>
                    <DataTemplate>
                        <StackPanel Orientation='Horizontal' Spacing='6' Margin='0,0,24,0' ToolTip.Tip='{Binding ToolTip}'>
                            <PathIcon Data='{Binding IconData}' Width='14' Height='14' Foreground='{DynamicResource SecondaryTextBrush}'/>
                            <TextBlock Text='{Binding Text}' FontSize='12' VerticalAlignment='Center' Foreground='{DynamicResource TextBrush}'/>
                            <Ellipse Width='9' Height='9' VerticalAlignment='Center' Fill='{Binding BadgeBrush}' IsVisible='{Binding HasBadge}'/>
                        </StackPanel>
                    </DataTemplate>
                </ItemsControl.ItemTemplate>
            </ItemsControl>
        </Border>

        <!-- About HMAD, over the window -->
        <Border Grid.Row='0' Grid.RowSpan='3' Name='hmadLanguagePanel' IsVisible='False' Background='#99000000'>
            <Border Background='{DynamicResource BackgroundBrush}' BorderBrush='{DynamicResource BorderBrush}' BorderThickness='1'
                    CornerRadius='8' Padding='24,20' MaxWidth='620' Margin='16' HorizontalAlignment='Center' VerticalAlignment='Center'>
                <StackPanel Spacing='10'>
                    <TextBlock Text='Change the language now?' FontSize='18' FontWeight='SemiBold' Foreground='{DynamicResource TextBrush}'/>
                    <TextBlock TextWrapping='Wrap' Foreground='{DynamicResource TextBrush}'
                               Text='The tools open are closed, then opened again in the language chosen: what is typed in them and not saved is lost.'/>
                    <WrapPanel Orientation='Horizontal' HorizontalAlignment='Right' Margin='0,6,0,0'>
                        <Button Name='hmadLanguageNowButton' Content='Change now' Margin='0,0,8,8'/>
                        <Button Name='hmadLanguageLaterButton' Content='At the next start' Margin='0,0,8,8'/>
                        <Button Name='hmadLanguageCancelButton' Content='Cancel' MinWidth='96' HorizontalContentAlignment='Center' Margin='0,0,0,8'/>
                    </WrapPanel>
                </StackPanel>
            </Border>
        </Border>
        <Border Grid.Row='0' Grid.RowSpan='3' Name='hmadAboutPanel' IsVisible='False' Background='#99000000'>
            <Border Background='{DynamicResource BackgroundBrush}' BorderBrush='{DynamicResource BorderBrush}' BorderThickness='1'
                    CornerRadius='8' Padding='24,20' MaxWidth='620' Margin='16' HorizontalAlignment='Center' VerticalAlignment='Center'>
                <StackPanel Spacing='10'>
                    <StackPanel Orientation='Horizontal' Spacing='14'>
                        <Image Name='hmadAboutLogoImage' Width='52' Height='52' VerticalAlignment='Center'
                               RenderOptions.BitmapInterpolationMode='HighQuality'/>
                        <StackPanel VerticalAlignment='Center'>
                            <TextBlock Text='HMAD' FontSize='22' FontWeight='Bold' Foreground='{DynamicResource TextBrush}'/>
                            <TextBlock Text='Harden Box for Samba AD - Management Tools' FontSize='13' Foreground='{DynamicResource TextBrush}'/>
                            <SelectableTextBlock Name='hmadVersionTextBlock' FontSize='13' Foreground='{DynamicResource SecondaryTextBrush}'/>
                        </StackPanel>
                    </StackPanel>
                    <TextBlock TextWrapping='Wrap' Foreground='{DynamicResource TextBrush}'
                               Text='Group Policy and directory management for Samba AD and Active Directory, on Windows and Linux.'/>
                    <TextBlock TextWrapping='Wrap' Foreground='{DynamicResource TextBrush}'
                               Text='HMAD is made from HGPM (PSGPOTools) and OADUC, by J&#233;r&#244;me Bezet-Torres and Nicolas BAUDIN.'/>
                    <SelectableTextBlock Name='hmadPathTextBlock' TextWrapping='Wrap' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    <!-- An add-on installed and not loaded, and why -->
                    <SelectableTextBlock Name='hmadAddOnTextBlock' TextWrapping='Wrap' FontSize='12' Foreground='#CA5010' IsVisible='False'/>
                    <SelectableTextBlock Name='hmadRuntimeTextBlock' TextWrapping='Wrap' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    <WrapPanel Orientation='Horizontal'>
                        <HyperlinkButton Name='hmadSourceLink' Content='Source code' Padding='0' Margin='0,0,16,0'/>
                        <HyperlinkButton Content='HGPM' NavigateUri='https://github.com/JM2K69/PSGPOTools' Padding='0' Margin='0,0,16,0'/>
                        <HyperlinkButton Content='OADUC' NavigateUri='https://github.com/JM2K69/OADUC' Padding='0' Margin='0,0,16,0'/>
                        <HyperlinkButton Content='hardenad.net' NavigateUri='https://hardenad.net/' Padding='0' Margin='0,0,16,0'/>
                        <TextBlock Text='Apache License 2.0' VerticalAlignment='Center' FontSize='12' Foreground='{DynamicResource SecondaryTextBrush}'/>
                    </WrapPanel>
                    <Button Name='hmadAboutCloseButton' Content='Close' HorizontalAlignment='Right' Margin='0,6,0,0' MinWidth='96'
                            HorizontalContentAlignment='Center'/>
                </StackPanel>
            </Border>
        </Border>
    </Grid>
</Window>
"@
}
