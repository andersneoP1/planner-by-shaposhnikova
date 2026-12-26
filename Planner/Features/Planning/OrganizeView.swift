import SwiftUI

struct OrganizeView: View {
    @Environment(Planner.self) private var app
    @State private var category = Category(name: "")
    @State private var tag = Tag(name: "")
    @State private var remove: UUID?
    var body: some View {
        List {
            Section(localized("Categories")) {
                ForEach(app.book.categories) { value in
                    Button {
                        category = value
                    } label: {
                        HStack {
                            Circle().fill(Color(rgb: value.color)).frame(width: 14, height: 14); Text(value.name)
                        }
                    }.swipeActions { Button(localized("Delete"), role: .destructive) { remove = value.id } }
                }
                TextField(localized("Name"), text: $category.name)
                ColorPicker(localized("Color"), selection: $category.color.paint, supportsOpacity: false)
                Button(localized("Save")) {
                    category.name = category.name.clean
                    app.change { book in
                        book.categories.removeAll { $0.id == category.id }
                        book.categories.append(category)
                    }
                    category = Category(name: "")
                }.disabled(
                    category.name.clean.isEmpty
                        || app.book.categories.contains {
                            $0.name.lowercased() == category.name.clean.lowercased() && $0.id != category.id
                        })
            }.paperRow()
            Section(localized("Tags")) {
                ForEach(app.book.tags) { value in
                    Button("#" + value.name) { tag = value }
                        .swipeActions { Button(localized("Delete"), role: .destructive) { remove = value.id } }
                }
                TextField(localized("Name"), text: $tag.name)
                Button(localized("Save")) {
                    tag.name = tag.name.clean
                    app.change { book in
                        book.tags.removeAll { $0.id == tag.id }
                        book.tags.append(tag)
                    }
                    tag = Tag(name: "")
                }.disabled(
                    tag.name.clean.isEmpty
                        || app.book.tags.contains {
                            $0.name.lowercased() == tag.name.clean.lowercased() && $0.id != tag.id
                        })
            }.paperRow()
        }
        .notebook(.eucalyptus).journalTitle(localized("organize"))
        .confirmationDialog(
            localized("deletePrompt"), isPresented: Binding(get: { remove != nil }, set: { if !$0 { remove = nil } }),
            titleVisibility: .visible, presenting: remove
        ) { id in
            Button(localized("Delete"), role: .destructive) {
                app.change { book in
                    book.tags.removeAll { $0.id == id }
                    book.categories.removeAll { $0.id == id }
                    for i in book.items.indices {
                        book.items[i].tags.removeAll { $0 == id }
                        if book.items[i].category == id { book.items[i].category = nil }
                    }
                }
                if category.id == id { category = Category(name: "") }
                if tag.id == id { tag = Tag(name: "") }
            }
        }
    }
}
