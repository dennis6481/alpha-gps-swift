enum Route: Hashable {
    case settings
    case help
    case troubleshooting
    case logs
    case deviceDetail(DeviceRow)
}
