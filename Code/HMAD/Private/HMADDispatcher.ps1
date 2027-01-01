# Called right before a loop of Avalonia that may run inside another one (a window opened from
# another one): its timers wake it up from the start.
#
# Avalonia (11.2.3, and still 11.3.9) forgets when its timers are due while it runs the blocks that
# waited for the input (Dispatcher.OnOSTimer), and sets it again only once they ended, or when the
# timer due first changes. A loop started by one of these blocks slept until the mouse moved when
# no timer due earlier was started in it: the theme of the settings is looked at every second, and
# the progress of an operation, or a test, waited for nothing.
function Restore-HMADDispatcherTimer {
    [CmdletBinding()]
    param()

    # Due first, it changes the timer due first, and so sets the wake-up again.
    $timer = [Avalonia.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(1)
    $timer.Add_Tick({ param($first) $first.Stop() })
    $timer.Start()
    # Unless another one is due within this millisecond: that one is late 2 ms later, and Avalonia runs
    # the late timers, then sets the wake-up of the next one, after each block. This one is the first
    # of the loop.
    [System.Threading.Thread]::Sleep(2)
    [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {}, [Avalonia.Threading.DispatcherPriority]::Send)
}
