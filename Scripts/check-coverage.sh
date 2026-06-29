#!/bin/zsh
set -euo pipefail

swift test --enable-code-coverage
JSON="$(swift test --show-codecov-path)"
PERCENT="$(
    jq -r '
        [
            .data[0].files[]
            | select(
                (.filename | contains("/Sources/MacSweepCore/")) or
                (.filename | contains("/Sources/MacSweepPlatform/FileSystem/")) or
                (.filename | contains("/Sources/MacSweepPlatform/Receipts/")) or
                (.filename | contains("/Sources/MacSweepPlatform/Applications/LiveApplicationResourceScanner.swift")) or
                (.filename | contains("/Sources/MacSweepPlatform/Permissions/SystemSettingsGateway.swift")) or
                (.filename | contains("/Sources/MacSweepPlatform/Settings/LaunchAtLoginGateway.swift")) or
                (.filename | contains("/Sources/MacSweepUI/State/AppStore.swift")) or
                (.filename | contains("/Sources/MacSweepUI/State/SettingsModel.swift")) or
                (.filename | contains("/Sources/MacSweepUI/Views/PresentationModels.swift")) or
                (.filename | contains("/Sources/MacSweepUI/Views/HistoryView.swift"))
            )
            | {covered: .summary.lines.covered, count: .summary.lines.count}
        ]
        | reduce .[] as $f ({covered: 0, count: 0};
            .covered += $f.covered
            | .count += $f.count
        )
        | (.covered / .count * 100)
    ' "$JSON"
)"
awk -v value="$PERCENT" 'BEGIN { if (value + 0 < 80) { print "line coverage below 80%: " value "%"; exit 1 } }'
print "line coverage: $PERCENT%"
