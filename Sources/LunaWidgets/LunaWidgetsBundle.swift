import SwiftUI
import WidgetKit

@main
struct LunaWidgetsBundle: WidgetBundle {
  var body: some Widget {
    SleepWindowWidget()
    #if os(iOS) && canImport(ActivityKit)
    SleepLiveActivity()
    #endif
  }
}
