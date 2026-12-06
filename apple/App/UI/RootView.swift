import SwiftUI

/// The app's SwiftUI root: start-up states, then the navigation stack with every model in the environment.
struct RootView: View {
  let services: AppServices
  @Bindable var router: Router

  var body: some View {
    content
      .environment(services)
      .environment(services.appLock)
      .environment(router)
  }

  @ViewBuilder
  private var content: some View {
    switch services.startup {
    case .opening:
      Color(uiColor: .systemBackground).ignoresSafeArea()
    case .failed(let message):
      StartFailureView(message: message) { services.openDatabase() }
    case .ready(let session):
      NavigationStack(path: $router.path) {
        HomeScreen()
          .navigationDestination(for: Route.self) { $0.screen }
      }
      .sheetStack(router)
      .environment(session)
      .environment(session.inboxDrainer)
      .environment(session.household)
    }
  }
}

struct StartFailureView: View {
  let message: String
  let retry: @MainActor () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Spentry couldn't start")
        .font(.system(size: 20, weight: .semibold))
        .foregroundStyle(Color(uiColor: .label))
      Text(message)
        .font(.system(size: 15))
        .foregroundStyle(Color(uiColor: .secondaryLabel))
      Button("Try again", action: retry)
        .font(.system(size: 17))
        .foregroundStyle(Color(uiColor: .link))
    }
    .padding(32)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    .background(Color(uiColor: .systemBackground))
  }
}
