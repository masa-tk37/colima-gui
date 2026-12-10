#if DEBUG
  import ColimaCore
  import SwiftUI

  private struct CardPreview: View {
    let scenario: VMControllerPreviews.Scenario

    var body: some View {
      PreviewHost {
        await VMControllerPreviews.make(scenario)
      } content: { scene in
        SidebarVMStatusCard(controller: scene.controller)
      }
      .frame(width: 220)
    }
  }

  #Preview("Card: running") {
    CardPreview(scenario: .running)
  }

  #Preview("Card: stopped") {
    CardPreview(scenario: .stopped)
  }

  #Preview("Card: not created") {
    CardPreview(scenario: .absent)
  }

  #Preview("Card: unknown state") {
    CardPreview(scenario: .unknown)
  }

  #Preview("Card: starting") {
    CardPreview(scenario: .starting)
  }

  #Preview("Card: last failure") {
    CardPreview(scenario: .startFailed)
  }

  #Preview("Card: data disk remains") {
    CardPreview(scenario: .dataDiskMayRemain)
  }
#endif
