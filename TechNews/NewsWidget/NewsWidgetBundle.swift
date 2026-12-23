import SwiftUI
import WidgetKit

@main
struct NewsWidgetBundle: WidgetBundle {
    var body: some Widget {
        NewsWidget()
        DigestWidget()
    }
}
