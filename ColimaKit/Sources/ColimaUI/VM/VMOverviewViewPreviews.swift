#if DEBUG
  import ColimaCore
  import SwiftUI

  @MainActor
  private struct OverviewScene {
    let base: VMControllerScene
    let monitor: VMUsageMonitor
    let diskUsage: DiskUsageStore
  }

  private struct OverviewPreview: View {
    let scenario: VMControllerPreviews.Scenario

    var body: some View {
      PreviewHost {
        let base = await VMControllerPreviews.make(scenario)
        return OverviewScene(
          base: base, monitor: VMUsageMonitor(controller: base.controller, cli: base.cli),
          diskUsage: await DiskUsageStorePreviews.make(.loaded, controller: base.controller))
      } content: { scene in
        VMOverviewView(
          controller: scene.base.controller,
          usageMonitor: scene.monitor, diskUsage: scene.diskUsage,
          retryRecreateResult: scene.base.retryResult
        )
        .task { await scene.monitor.run() }
      }
      .frame(width: 900, height: 640)
    }
  }

  private struct UsagePreview: View {
    let scenario: VMUsageMonitorPreviews.Scenario
    let width: CGFloat
    var disk = DiskUsageStorePreviews.Scenario.loaded

    var body: some View {
      PreviewHost {
        let usage = await VMUsageMonitorPreviews.make(scenario)
        return (usage, await DiskUsageStorePreviews.make(disk, controller: usage.controller))
      } content: { usage, diskUsage in
        VMOverviewView(
          controller: usage.controller, usageMonitor: usage.monitor, diskUsage: diskUsage
        )
        .task { await usage.monitor.run() }
      }
      .frame(width: width, height: 720)
    }
  }

  #Preview("Running with charts") {
    UsagePreview(scenario: .runningWithGaps, width: 900)
  }

  #Preview("Disk usage unavailable") {
    UsagePreview(scenario: .runningWithoutGaps, width: 900, disk: .failed)
  }

  #Preview("Build cache delete confirmation") {
    UsagePreview(scenario: .runningWithoutGaps, width: 900, disk: .pendingPrune)
  }

  #Preview("Build cache deleted") {
    UsagePreview(scenario: .runningWithoutGaps, width: 900, disk: .pruned)
  }

  #Preview("Running, no samples yet") {
    UsagePreview(scenario: .runningNoSamplesYet, width: 900)
  }

  #Preview("Narrow (stacked)") {
    UsagePreview(scenario: .runningWithoutGaps, width: 600)
  }

  #Preview("Stopped") {
    OverviewPreview(scenario: .stopped)
  }

  #Preview("Running") {
    OverviewPreview(scenario: .running)
  }

  #Preview("In progress (start output)") {
    OverviewPreview(scenario: .starting)
  }

  #Preview("In progress (abort available)") {
    OverviewPreview(scenario: .startingAbortable)
  }

  #Preview("Failed (start)") {
    OverviewPreview(scenario: .startFailed)
  }

  #Preview("Broken state") {
    OverviewPreview(scenario: .broken)
  }

  #Preview("Not created") {
    OverviewPreview(scenario: .absent)
  }

  #Preview("Status unavailable") {
    OverviewPreview(scenario: .unknown)
  }

  #Preview("Colima not detected") {
    OverviewPreview(scenario: .colimaMissing)
  }

  #Preview("Data disk may remain") {
    OverviewPreview(scenario: .dataDiskMayRemain)
  }

  #Preview("Data disk retry rejected") {
    OverviewPreview(scenario: .dataDiskMayRemainRetryRefused)
  }
#endif
