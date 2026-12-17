import SwiftUI

struct Review: View {
    @ObservedObject var model: Model
    let review: DeletionReview

    var body: some View {
        VStack(spacing: 8) {
            Text(review.explanation).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Cancel") { model.deletion = nil }
                Button("Delete", role: .destructive) { model.confirmDeletion(review) }
            }.buttonStyle(.bordered)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary))
        .padding(.horizontal, 12)
        .id(review.id)
    }
}
