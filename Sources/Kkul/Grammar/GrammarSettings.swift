#if PRIVATE_COURSE
import KkulKit
import SwiftUI

/// Settings > Grammar: which courses the Grammar tab shows.
struct GrammarSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Toggle("Show \(CourseNames.name)", isOn: $model.showsCourse)
        } footer: {
            Text("A popular free YouTube course: 100 short videos, friendly and step by step. The official list (NIKL, 336 points) always shows; points both teach share one mark.")
        }
    }
}
#endif
