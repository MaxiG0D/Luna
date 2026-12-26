import SwiftUI
import WidgetKit

@main
struct LunaWidgetsBundle: WidgetBundle {
  var body: some Widget {
    SweetSpotWidget()
    #if os(iOS) && canImport(ActivityKit)
    SleepLiveActivity()
    #endif
  }
}
