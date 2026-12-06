# Shows whether the macropad (VID_1189 PID_8890) is connected.
Get-PnpDevice -PresentOnly | Where-Object { $_.InstanceId -match 'VID_1189&PID_8890' } |
    Format-Table Status, Class, FriendlyName, InstanceId -AutoSize
