import SwiftUI

/// Rating buttons, tags and note for one day. Every change saves itself.
struct DayEditor: View {
    @Environment(JournalStore.self) private var store
    let day: DayID

    @State private var isAddingTag = false
    @State private var newTag = ""
    @FocusState private var isEditingNote: Bool

    private var entry: Entry? { store.entry(for: day) }

    var body: some View {
        VStack(spacing: 16) {
            Card {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.map { RatingWord.text(for: $0.rating) } ?? "How was it?")
                        .font(.title2.bold())
                        .contentTransition(.opacity)
                    Spacer()
                    if let entry {
                        Text("\(entry.rating)/10")
                            .font(.title3.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(Entry.ratings, id: \.self) { ratingButton($0) }
                }
            }
            .sensoryFeedback(.selection, trigger: entry?.rating)

            if let entry {
                tagCard(entry)
                noteCard
            } else {
                Text("Pick a rating to add tags and a note.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .animation(.snappy(duration: 0.2), value: entry?.rating)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { isEditingNote = false }
            }
        }
        .alert("New tag", isPresented: $isAddingTag) {
            TextField("Name", text: $newTag)
            Button("Add") {
                if let tag = store.addTag(newTag), !(entry?.tags.contains(tag) ?? true) {
                    store.toggleTag(tag, for: day)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func ratingButton(_ rating: Int) -> some View {
        let isSelected = entry?.rating == rating
        return Button { store.rate(day, rating) } label: {
            Text("\(rating)")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.ink(for: rating))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Theme.color(for: rating), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(.primary, lineWidth: 3)
                            .padding(-4)
                    }
                }
                .opacity(entry == nil || isSelected ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(!store.canRate(day))
        .accessibilityLabel("\(rating), \(RatingWord.text(for: rating))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func tagCard(_ entry: Entry) -> some View {
        Card(title: "What shaped it?") {
            FlowLayout {
                ForEach(store.journal.tags, id: \.self) { tag in
                    let isOn = entry.tags.contains(tag)
                    Button { store.toggleTag(tag, for: day) } label: {
                        Text(tag)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .foregroundStyle(isOn ? Color(uiColor: .systemBackground) : .primary)
                            .background(isOn ? Color.primary : Theme.empty, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
                Button {
                    newTag = ""
                    isAddingTag = true
                } label: {
                    Label("New", systemImage: "plus")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 40)
                        .overlay(Capsule().strokeBorder(.quaternary))
                }
                .accessibilityLabel("New tag")
            }
        }
    }

    private var noteCard: some View {
        Card(title: "Note") {
            TextField("What happened?", text: note, axis: .vertical)
                .lineLimit(3...12)
                .focused($isEditingNote)
        }
    }

    private var note: Binding<String> {
        Binding { entry?.note ?? "" } set: { store.setNote($0, for: day) }
    }
}

/// The editor in a sheet, for any day other than today.
struct DaySheet: View {
    @Environment(JournalStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let day: DayID
    @State private var isConfirmingClear = false

    var body: some View {
        NavigationStack {
            ScrollView {
                DayEditor(day: day).padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(day.mediumName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if store.entry(for: day) != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Clear", role: .destructive) { isConfirmingClear = true }
                    }
                }
            }
            .confirmationDialog("Clear this day?", isPresented: $isConfirmingClear, titleVisibility: .visible) {
                Button("Clear day", role: .destructive) { store.clear(day) }
            } message: {
                Text("This removes its rating, tags and note.")
            }
        }
    }
}
