import SwiftUI

/// Chronological editing: the world's history as eras and events along a rail.
struct ChronicleMockup: View {
    @State private var selectedEra = "ash"
    @State private var selectedEvent = MockData.featuredEvent.id

    var body: some View {
        AdaptiveLayout { layout in
            switch layout {
            case .compact: compact
            case .regular, .wide: split(layout)
            }
        }
        .odinBackground()
        .navigationTitle("Chronicle")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("Filter", systemImage: "line.3.horizontal.decrease") {}
                Button("Add Event", systemImage: "plus") {}
            }
        }
    }

    private var compact: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                EraRibbon(selected: $selectedEra, isProportional: false)
                TimelineList(selectedEvent: nil)
            }
            .padding(OdinMetrics.screenPadding)
        }
    }

    private func split(_ layout: LayoutClass) -> some View {
        VStack(spacing: 16) {
            EraRibbon(selected: $selectedEra)
            HStack(alignment: .top, spacing: 20) {
                ScrollView {
                    TimelineList(selectedEvent: selectedEvent)
                }
                .frame(width: layout == .wide ? 390 : 290)
                ScrollView {
                    EventEditorPanel(event: MockData.featuredEvent)
                }
            }
        }
        .padding(.horizontal, OdinMetrics.screenPadding)
        .padding(.top, 12)
    }
}

// MARK: - Era ribbon

/// The ages of the world as a proportional banner. Tapping an age scrolls the chronicle to it.
private struct EraRibbon: View {
    @Binding var selected: String
    var isProportional = true

    private func weight(of era: MockData.Era) -> CGFloat {
        isProportional ? era.weight : 1
    }

    var body: some View {
        GeometryReader { geo in
            let total = MockData.eras.reduce(0) { $0 + weight(of: $1) }
            HStack(spacing: 0) {
                ForEach(MockData.eras) { era in
                    segment(era)
                        .frame(width: geo.size.width * weight(of: era) / total)
                }
            }
        }
        .frame(height: 54)
        .clipShape(.rect(cornerRadius: OdinMetrics.cornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                .strokeBorder(Color.odinGold.opacity(0.6), lineWidth: 1)
        )
    }

    private func segment(_ era: MockData.Era) -> some View {
        let isOn = era.id == selected
        return Button { selected = era.id } label: {
            VStack(spacing: 2) {
                Text(era.name)
                    .odinEngraved(.odinSmallLabel, tracking: 1.2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(era.span)
                    .font(.odinCaption)
                    .opacity(0.8)
            }
            .padding(.horizontal, 6)
            .foregroundStyle(isOn ? Color.odinParchment : Color.odinInk)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isOn ? Color.odinForest : Color.odinVellum)
            .overlay(alignment: .trailing) {
                Rectangle().fill(Color.odinGold.opacity(0.5)).frame(width: 0.75)
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Timeline

private struct TimelineList: View {
    let selectedEvent: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(MockData.eras) { era in
                EraMarker(era: era)
                ForEach(MockData.events(in: era)) { event in
                    TimelineRow(event: event, isSelected: event.id == selectedEvent)
                }
            }
        }
    }
}

private struct EraMarker: View {
    let era: MockData.Era

    var body: some View {
        HStack(spacing: 12) {
            Diamond()
                .stroke(Color.odinGold, lineWidth: 1)
                .frame(width: 22, height: 10)
            VStack(alignment: .leading, spacing: 0) {
                Text(era.name)
                    .odinEngraved(.odinLabel, tracking: 2)
                    .foregroundStyle(Color.odinInk)
                Text(era.span)
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
        }
        .padding(.vertical, 10)
    }
}

private struct TimelineRow: View {
    let event: MockData.Event
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TimelineRail(isTurningPoint: event.isTurningPoint, isHighlighted: isSelected)
            card.padding(.bottom, 12)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var card: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(event.year)
                        .odinEngraved(.odinSmallLabel, tracking: 1.5)
                        .foregroundStyle(Color.odinGold)
                    if event.isTurningPoint {
                        Text("· Turning point")
                            .font(.odinCaption)
                            .foregroundStyle(Color.odinInkFaded)
                    }
                }
                Text(event.title)
                    .font(.odinHeadline)
                    .foregroundStyle(Color.odinInk)
                Label(event.place, systemImage: "mappin.and.ellipse")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkFaded)
            }
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.footnote)
                .foregroundStyle(Color.odinInkGhost)
                .padding(.top, 2)
        }
        .odinCard(padding: 14)
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: OdinMetrics.cornerRadius)
                    .strokeBorder(Color.odinForest, lineWidth: 1.5)
            }
        }
    }
}

// MARK: - Editor

private struct EventEditorPanel: View {
    let event: MockData.Event
    @State private var title: String
    @State private var year: String
    @State private var summary: String
    @State private var isTurningPoint: Bool

    init(event: MockData.Event) {
        self.event = event
        _title = State(initialValue: event.title)
        _year = State(initialValue: "412")
        _summary = State(initialValue: event.summary)
        _isTurningPoint = State(initialValue: event.isTurningPoint)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Edit Event")
                    .odinEngraved(.odinSmallLabel, tracking: 2)
                    .foregroundStyle(Color.odinInkFaded)
                Spacer()
                Label("Saved", systemImage: "checkmark")
                    .font(.odinCaption)
                    .foregroundStyle(Color.odinInkGhost)
            }
            OdinField(label: "Title") {
                TextField("Title", text: $title).font(.odinHeadline)
            }
            HStack(spacing: 12) {
                OdinField(label: "Age") { pickerLabel("Age of Ash") }
                OdinField(label: "Year") { TextField("Year", text: $year) }
                    .frame(width: 96)
            }
            OdinField(label: "Place") {
                HStack {
                    Label(event.place, systemImage: "mappin.and.ellipse")
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.odinInkGhost)
                }
            }
            OdinField(label: "Who Was There") {
                FlowLayout(spacing: 6) {
                    ForEach(event.people, id: \.self) { OdinChip(text: $0, systemImage: "person") }
                    OdinChip(text: "Add", systemImage: "plus", isAddButton: true)
                }
            }
            OdinField(label: "Account") {
                TextEditor(text: $summary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 120)
            }
            Toggle(isOn: $isTurningPoint) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Turning point").font(.odinHeadline).foregroundStyle(Color.odinInk)
                    Text("Marked in gold on the chronicle").font(.odinCaption).foregroundStyle(Color.odinInkFaded)
                }
            }
            .tint(.odinForest)
            HStack {
                Button("Delete") {}
                    .font(.odinLabel)
                    .foregroundStyle(Color.odinEmber)
                Spacer()
                Button("Open Event Page") {}
                    .buttonStyle(.odinSecondary)
                    .frame(maxWidth: 220)
            }
        }
        .odinCard(padding: 20)
    }

    private func pickerLabel(_ text: String) -> some View {
        HStack {
            Text(text)
            Spacer()
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption)
                .foregroundStyle(Color.odinInkGhost)
        }
    }
}
