# List of hostnames
$computers = @(
    "KAL034567", "KAL035186", "KAL030065", "KAL037473", "KAL036772",
    "KAL036594", "KAL036797", "KAL032917", "KAL031810", "KAL034760",
    "KAL037258", "KAL038235", "KAL034909", "KAL035859", "KAL035873",
    "KAL038131", "KAL037872", "KAL037763", "KAL034074"
)

$results = foreach ($computer in $computers) {
    $status = Test-Connection -ComputerName $computer -Count 1 -Quiet -ErrorAction SilentlyContinue

    [PSCustomObject]@{
        ComputerName = $computer
        Status       = if ($status) { "Online" } else { "Offline" }
        Timestamp    = (Get-Date)
    }
}

# Display results
$results 

#| Format-Table
