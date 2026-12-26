import ColimaCore
import SwiftUI

struct ResourceListGate<Rows: Sendable, Content: View>: View {
  let snapshot: ResourceSnapshot<Rows>
  let controller: VMController
  let failureTitle: LocalizedStringResource
  let loadingTitle: LocalizedStringResource
  let retry: @MainActor () async -> Void
  @ViewBuilder let content: (Rows) -> Content

  var body: some View {
    state
      // An empty-state view is only as tall as its text, so a bar the owner puts on top would sit mid-screen.
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  @ViewBuilder
  private var state: some View {
    if let rows = snapshot.value, controller.dockerAvailability == .ready {
      content(rows)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A system bar over the list, so the scroll edge effect separates it instead of a drawn background.
        .safeAreaBar(edge: .top) {
          if let error = snapshot.error {
            ListErrorBanner(error: error, controller: controller)
          }
        }
    } else if controller.dockerAvailability != .ready || snapshot.error?.isConnectionFailure == true
    {
      DockerGateView(controller: controller, engineError: snapshot.error, retry: retry)
    } else if let error = snapshot.error {
      let reason = error.displayMessage
      ContentUnavailableView {
        Label(failureTitle, systemImage: "exclamationmark.triangle")
      } description: {
        Text(verbatim: reason).lineLimit(2)
      } actions: {
        ErrorDetailsButton(reason: reason)
        Button(LocalizedStringResource("Retry", bundle: #bundle)) { Task { await retry() } }
      }
    } else {
      ProgressView(loadingTitle)
    }
  }
}

struct ListErrorBanner: View {
  let error: DockerError
  let controller: VMController

  var body: some View {
    let text =
      error.isConnectionFailure
      ? EngineGuidance(observation: controller.observation).message
      : error.displayMessage
    HStack(alignment: .firstTextBaseline) {
      Label {
        VStack(alignment: .leading, spacing: 2) {
          Text(verbatim: text).lineLimit(2)
          Text("Showing the last list that loaded.", bundle: #bundle).foregroundStyle(.secondary)
        }
      } icon: {
        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
      }
      Spacer(minLength: 8)
      ErrorDetailsButton(reason: text)
    }
    .font(.callout)
    .multilineTextAlignment(.leading)
    .padding(.horizontal, 12)
    .padding(.vertical, 8)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
