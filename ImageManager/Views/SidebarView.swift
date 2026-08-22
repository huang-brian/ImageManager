import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var library: LibraryViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {

                // Root folder label
                if let root = library.rootURL {
                    Label(root.lastPathComponent, systemImage: "folder.fill")
                        .font(.headline)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.top, 8)
                }

                Divider()

                // ── Date source toggle ──────────────────────────────────────
                sectionBox("Date Source") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(isOn: Binding(
                            get: { library.useFilenameDate },
                            set: { _ in library.toggleDateSource() }
                        )) {
                            Text("Prefer filename dates")
                                .font(.callout)
                        }

                        Text(library.useFilenameDate
                             ? "Directory → filename → metadata → filesystem"
                             : "Directory → metadata → filename → filesystem")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                // ── Sort ────────────────────────────────────────────────────
                sectionBox("Sort") {
                    VStack(alignment: .leading, spacing: 6) {
                        sortPicker("By", selection: Binding(
                            get: { library.sortField },
                            set: { library.sortField = $0; library.applyFiltersAndSort() }
                        ), values: SortField.allCases)

                        sortPicker("Order", selection: Binding(
                            get: { library.sortOrder },
                            set: { library.sortOrder = $0; library.applyFiltersAndSort() }
                        ), values: SortOrder.allCases)
                    }
                }

                // ── Year filter ─────────────────────────────────────────────
                sectionBox("Year") {
                    if library.availableYears.isEmpty {
                        Text("No images loaded")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 3) {
                            allYearsRow
                            ForEach(library.availableYears, id: \.self) { year in
                                yearRow(year)
                            }
                        }
                    }
                }

                // ── Month filter ────────────────────────────────────────────
                if !library.filter.years.isEmpty || !library.availableMonths.isEmpty {
                    sectionBox("Month") {
                        monthGrid
                    }
                }

                // ── More filters ────────────────────────────────────────────
                sectionBox("Filters") {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle("Conflicts only", isOn: Binding(
                            get: { library.filter.onlyConflicts },
                            set: { library.filter.onlyConflicts = $0; library.applyFiltersAndSort() }
                        ))
                        .font(.callout)

                        Picker("Date source", selection: Binding(
                            get: { library.filter.dateSourceFilter },
                            set: { library.filter.dateSourceFilter = $0; library.applyFiltersAndSort() }
                        )) {
                            Text("Any").tag(Optional<DateSource>.none)
                            ForEach(DateSource.allCases) { src in
                                Text(src.rawValue).tag(Optional(src))
                            }
                        }
                        .font(.callout)

                        if library.filter.isActive {
                            Button("Clear All Filters") {
                                library.filter = GalleryFilter()
                                library.applyFiltersAndSort()
                            }
                            .font(.caption)
                            .foregroundColor(.red)
                            .padding(.top, 2)
                        }
                    }
                }
            }
            .padding(.bottom, 16)
        }
    }

    // MARK: - Year rows

    private var allYearsRow: some View {
        HStack {
            Image(systemName: library.filter.years.isEmpty ? "checkmark.square.fill" : "square")
                .foregroundColor(library.filter.years.isEmpty ? .accentColor : .secondary)
            Text("All years")
                .font(.callout)
            Spacer()
            Text("\(library.allFiles.count)")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            library.filter.years = []
            library.applyFiltersAndSort()
        }
    }

    private func yearRow(_ year: Int) -> some View {
        let selected = library.filter.years.contains(year)
        let count    = library.allFiles.filter { $0.year == year }.count
        return HStack {
            Image(systemName: selected ? "checkmark.square.fill" : "square")
                .foregroundColor(selected ? .accentColor : .secondary)
            Text(String(year)).font(.callout)
            Spacer()
            Text("\(count)")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if selected { library.filter.years.remove(year) }
            else        { library.filter.years.insert(year) }
            library.applyFiltersAndSort()
        }
    }

    // MARK: - Month grid (3 columns)

    private let monthAbbr = ["Jan","Feb","Mar","Apr","May","Jun",
                              "Jul","Aug","Sep","Oct","Nov","Dec"]

    private var monthGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())],
                  spacing: 4) {
            ForEach(1...12, id: \.self) { month in
                let sel = library.filter.months.contains(month)
                Text(monthAbbr[month - 1])
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(sel ? Color.accentColor : Color(NSColor.controlBackgroundColor))
                    )
                    .foregroundColor(sel ? .white : .primary)
                    .onTapGesture {
                        if sel { library.filter.months.remove(month) }
                        else   { library.filter.months.insert(month) }
                        library.applyFiltersAndSort()
                    }
            }
        }
    }

    // MARK: - Helpers

    @ViewBuilder
    private func sectionBox<Content: View>(_ title: String,
                                           @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundColor(.secondary)
                .padding(.horizontal, 10)
            content()
                .padding(.horizontal, 10)
        }
    }

    private func sortPicker<T: RawRepresentable & CaseIterable & Identifiable & Hashable>(
        _ label: String,
        selection: Binding<T>,
        values: [T]
    ) -> some View where T.RawValue == String, T.AllCases == [T] {
        HStack {
            Text(label)
                .font(.callout)
                .foregroundColor(.secondary)
                .frame(width: 34, alignment: .leading)
            Picker("", selection: selection) {
                ForEach(values, id: \.id) { v in
                    Text(v.rawValue).tag(v)
                }
            }
            .labelsHidden()
        }
    }
}
