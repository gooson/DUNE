import SwiftUI

/// A short, local-first intake flow. The store owns persistence and delivery state.
struct WatchIntakeView: View {
    private enum Page {
        case quick
        case more
        case custom
        case coffee
        case coffeeChoose
        case coffeeTime
        case coffeeValue
        case favoriteName
        case confirmation
    }

    private enum CoffeeValue {
        case caffeine
        case volume
    }

    @State private var store = WatchIntakeStore.shared
    @State private var page: Page = .quick
    @State private var selectedKind: IntakeKind = .water
    @State private var amount = 250
    @State private var consumedAt = Date()
    @State private var usesPastTime = false
    @State private var savedRecord: IntakeRecord?
    @State private var undone = false
    @State private var errorMessage: String?
    @State private var today = Date()
    @State private var coffeeName = ""
    @State private var coffeeMG = 0
    @State private var coffeeML: Int?
    @State private var coffeeIncludesWater = false
    @State private var halfCups = 2
    @State private var editingValue: CoffeeValue = .caffeine
    @State private var numericValue = 100
    @State private var draftIncludesWater = false
    @State private var favoriteName = ""
    @FocusState private var isCrownFocused: Bool

    private var title: LocalizedStringKey {
        switch page {
        case .quick, .more, .confirmation: "Intake"
        case .custom: "Custom Intake"
        default: "Coffee"
        }
    }

    var body: some View {
        GeometryReader { viewport in
            content(compact: viewport.size.width < 180)
        }
        .navigationTitle(title)
        .onAppear {
            today = Date()
            store.refresh()
        }
    }

    private func content(compact: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                switch page {
                case .quick:
                    quickContent
                case .more:
                    moreContent
                case .custom:
                    customContent
                case .coffee:
                    coffeeContent
                case .coffeeChoose:
                    coffeeChooseContent
                case .coffeeTime:
                    coffeeTimeContent
                case .coffeeValue:
                    coffeeValueContent(compact: compact)
                case .favoriteName:
                    favoriteNameContent
                case .confirmation:
                    confirmationContent(compact: compact)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.bottom, 12)
        }
        .id(page)
    }

    private var quickContent: some View {
        let summary = store.summary(on: today)
        let recentWater = store.recentRecord(kind: .water)
        let recentCaffeine = store.recentRecord(kind: .caffeine)
        let hasRecent = recentWater != nil || recentCaffeine != nil
        return VStack(alignment: .leading, spacing: 8) {
            if let recentWater {
                repeatIntakeButton(recentWater)
            } else {
                waterPresets
            }
            if let recentCaffeine {
                repeatIntakeButton(recentCaffeine)
            } else {
                coffeeButton
            }
            if hasRecent {
                Button {
                    page = .more
                } label: {
                    Label("Other intake options", systemImage: "slider.horizontal.3")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("watch-intake-more")
            }

            totals(summary)
            summaryDetails(summary)

            if !hasRecent { customButton }

            if store.failedCount > 0 {
                Text("iPhone transfer failed")
                    .font(.footnote)
                    .foregroundStyle(.orange)
                retryButton
            } else if store.pendingCount > 0 {
                Text("Waiting for iPhone")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if store.hasSnapshot(on: today) {
                Text("iPhone totals received")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let errorMessage { errorLabel(errorMessage) }
        }
    }

    private var moreContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { page = .quick } label: {
                Label("Quick Options", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("watch-intake-more-back")
            waterPresets
            coffeeButton
            customButton
            if let errorMessage { errorLabel(errorMessage) }
        }
    }

    private var waterPresets: some View {
        HStack(spacing: 8) {
            preset(.water, amount: 250, title: "250 mL", id: "watch-intake-water-250")
            preset(.water, amount: 500, title: "500 mL", id: "watch-intake-water-500")
        }
    }

    private var coffeeButton: some View {
        Button {
            resetCoffee()
            page = .coffee
        } label: {
            Label("Coffee", systemImage: "cup.and.saucer.fill")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .background(DS.Color.desertBronze.opacity(0.20), in: Capsule())
        .accessibilityIdentifier("watch-intake-coffee-open")
    }

    private var customButton: some View {
        Button {
            selectedKind = .water
            amount = 250
            consumedAt = Date()
            usesPastTime = false
            errorMessage = nil
            page = .custom
        } label: {
            Label("Custom Amount & Time", systemImage: "slider.horizontal.3")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .accessibilityIdentifier("watch-intake-custom")
    }

    private func repeatIntakeButton(_ record: IntakeRecord) -> some View {
        let isWater = record.kind == .water
        let color: Color = isWater ? .cyan : DS.Color.desertBronze
        let name = isWater ? String(localized: "Water") : record.coffee?.name ?? String(localized: "Caffeine")
        let quantity = "\(record.amount.formatted()) \(record.kind.unit)"
        return Button {
            save(kind: record.kind, amount: record.amount, at: .now, coffee: record.coffee)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isWater ? "drop.fill" : "cup.and.saucer.fill")
                    .font(.title3.weight(.semibold))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                    Text("Record again")
                        .font(.caption2.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(verbatim: "+ \(quantity)")
                        .font(.title3.weight(.bold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    if let coffee = record.coffee, let volume = coffee.volumeML {
                        Group {
                            if coffee.includesWater {
                                Text("\(volume, specifier: "%lld") mL counted toward water")
                            } else {
                                Text("\(volume, specifier: "%lld") mL drink")
                            }
                        }
                        .font(.caption2)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .foregroundStyle(isWater ? Color.cyan : Color.primary)
            .background(color.opacity(0.23), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(isWater ? "watch-intake-repeat-water" : "watch-intake-repeat-caffeine")
    }

    private func totals(_ summary: IntakeSummary) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if summary.water != nil || summary.caffeine != nil {
                Text("Today").foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { totalValues(summary) }
                    VStack(alignment: .leading, spacing: 2) { totalValues(summary) }
                }
            } else if store.hasSnapshot(on: today) {
                Text("No intake recorded today")
            }
            if !store.hasSnapshot(on: today) {
                Text("iPhone totals not received yet")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption2.weight(.semibold))
        .padding(.top, 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch-intake-summary")
    }

    @ViewBuilder
    private func totalValues(_ summary: IntakeSummary) -> some View {
        if let water = summary.water {
            Label("\(water.formatted()) mL", systemImage: "drop.fill")
                .foregroundStyle(.cyan)
        } else if store.hasSnapshot(on: today) {
            Label("Water not recorded", systemImage: "drop")
                .foregroundStyle(.secondary)
        }
        if let caffeine = summary.caffeine {
            Label("\(caffeine.formatted()) mg", systemImage: "cup.and.saucer.fill")
                .foregroundStyle(.white)
        } else if store.hasSnapshot(on: today) {
            Label("Caffeine not recorded", systemImage: "cup.and.saucer")
                .foregroundStyle(.secondary)
        }
    }

    private func summaryDetails(_ summary: IntakeSummary) -> some View {
        let goals = store.goals(on: today)
        return VStack(alignment: .leading, spacing: 3) {
            if let water = summary.water, let goal = goals.water,
               let progress = summary.waterProgress(goal: goal) {
                ProgressView(value: min(progress, 1))
                    .tint(.cyan)
                    .accessibilityLabel("Water goal progress")
                Text("\(water.formatted()) of \(goal.formatted()) mL")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let last = summary.lastCaffeineAt {
                Text("Last caffeine: \(last.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if let limit = goals.caffeine {
                Text("Caffeine limit: \(limit.formatted()) mg")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func preset(_ kind: IntakeKind, amount: Int, title: LocalizedStringKey, id: String) -> some View {
        Button {
            save(kind: kind, amount: amount, at: Date())
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                Image(systemName: kind == .water ? "drop.fill" : "cup.and.saucer.fill")
                    .font(.caption)
                Text(title)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: kind == .water ? 52 : 44, alignment: .leading)
            .foregroundStyle(kind == .water ? Color.cyan : Color.white)
            .background((kind == .water ? Color.cyan : Color.brown).opacity(0.23), in: RoundedRectangle(cornerRadius: 13))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
        .accessibilityLabel(kind == .water
            ? String(localized: "Record water now") + ", " + String(amount) + " mL"
            : String(localized: "Record caffeine now") + ", " + String(amount) + " mg")
        .buttonStyle(.plain)
    }

    private var customContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Water") { selectCustom(.water) }
                    .tint(selectedKind == .water ? .cyan : .gray)
                    .accessibilityIdentifier("watch-intake-custom-water")
                Button("Caffeine") { selectCustom(.caffeine) }
                    .tint(selectedKind == .caffeine ? .brown : .gray)
                    .accessibilityIdentifier("watch-intake-custom-caffeine")
            }
            .buttonStyle(.bordered)
            .frame(minHeight: 44)

            TextField(selectedKind == .water ? "Amount (mL)" : "Amount (mg)", value: $amount, format: .number)
                .accessibilityIdentifier("watch-intake-amount")

            Toggle("Earlier time", isOn: $usesPastTime)
                .onChange(of: usesPastTime) { _, enabled in
                    if !enabled { consumedAt = Date() }
                }

            if usesPastTime {
                DatePicker(
                    "Date and time",
                    selection: $consumedAt,
                    in: (Calendar.current.date(byAdding: .day, value: -30, to: today) ?? today)...Date(),
                    displayedComponents: [.date, .hourAndMinute]
                )
                .accessibilityIdentifier("watch-intake-time")
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("watch-intake-error")
            }

            Button("Save Intake") {
                save(kind: selectedKind, amount: amount, at: usesPastTime ? consumedAt : Date())
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("watch-intake-save")

            Button("Quick Options") {
                errorMessage = nil
                page = .quick
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private var coffeeContent: some View {
        let cup = coffeeServing()
        let scaled = cup.scaled(halfCups: halfCups)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                page = .coffeeChoose
            } label: {
                Label(coffeeName.isEmpty ? String(localized: "My coffee") : coffeeName,
                      systemImage: store.favorites.contains(cup) ? "star.fill" : "star")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .background(DS.Color.desertBronze.opacity(0.16), in: Capsule())
            .accessibilityIdentifier("watch-intake-favorites")

            HStack(spacing: 4) {
                Button { halfCups = max(1, halfCups - 1) } label: {
                    Image(systemName: "minus")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .background(.quaternary, in: Circle())
                }
                .disabled(halfCups <= 1 || scaled == nil)
                .accessibilityLabel("Less coffee")
                .accessibilityIdentifier("watch-intake-coffee-less")
                Spacer(minLength: 0)
                coffeeCupsLabel
                Spacer(minLength: 0)
                Button { halfCups = min(20, halfCups + 1) } label: {
                    Image(systemName: "plus")
                        .font(.body.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .background(.quaternary, in: Circle())
                }
                .disabled(halfCups >= 20 || cup.scaled(halfCups: halfCups + 1) == nil)
                .accessibilityLabel("More coffee")
                .accessibilityIdentifier("watch-intake-coffee-more")
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button { editCoffee(.volume) } label: {
                    Group {
                        if let volume = scaled?.volumeML ?? coffeeML {
                            Text("\(volume) mL")
                        }
                        else { Text("Add mL") }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .foregroundStyle(.cyan)
                .background(Color.cyan.opacity(coffeeIncludesWater ? 0.22 : 0.08), in: Capsule())
                .accessibilityIdentifier("watch-intake-coffee-ml")
                Button { editCoffee(.caffeine) } label: {
                    Group {
                        if let scaled { Text("\(scaled.caffeineMG) mg") }
                        else { Text("Add mg") }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .foregroundStyle(.primary)
                .background(DS.Color.desertBronze.opacity(0.12), in: Capsule())
                .accessibilityIdentifier("watch-intake-coffee-mg")
            }
            .font(.footnote.weight(.semibold))
            .minimumScaleFactor(0.76)
            .lineLimit(1)
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                Button {
                    page = .coffeeTime
                } label: {
                    Label(usesPastTime ? consumedAt.formatted(date: .omitted, time: .shortened) : String(localized: "Now"),
                          systemImage: "clock")
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .background(Color.secondary.opacity(0.20), in: Capsule())
                .accessibilityIdentifier("watch-intake-coffee-time")
                Button("Record") { saveCoffee() }
                    .disabled(scaled == nil)
                    .tint(DS.Color.warmGlow)
                    .accessibilityIdentifier("watch-intake-coffee-save")
            }
            .buttonStyle(.borderedProminent)

            if let errorMessage { errorLabel(errorMessage) }
            Button("Quick Options") { page = .quick; errorMessage = nil }
                .frame(minHeight: 44)
        }
    }

    private var coffeeChooseContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            if coffeeMG > 0 {
                Text("\(coffeeMG, specifier: "%lld") mg / cup")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button("Save One Cup") {
                favoriteName = coffeeName
                page = .favoriteName
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .disabled(coffeeMG == 0)
            .accessibilityIdentifier("watch-intake-coffee-favorite-save")
            ForEach(Array(store.favorites.enumerated()), id: \.offset) { index, serving in
                Button {
                    selectFavorite(serving)
                    page = .coffee
                } label: {
                    VStack(alignment: .leading) {
                        Text(serving.name ?? String(localized: "Coffee"))
                        Text("\(serving.caffeineMG) mg")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("watch-intake-favorite-\(index)")
            }
            Button("Coffee") { page = .coffee }
                .frame(minHeight: 44)
        }
    }

    private var coffeeTimeContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button("Now") {
                usesPastTime = false
                consumedAt = Date()
                page = .coffee
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            DatePicker("Earlier time", selection: $consumedAt,
                       in: (Calendar.current.date(byAdding: .day, value: -30, to: today) ?? today)...Date(),
                       displayedComponents: [.date, .hourAndMinute])
                .accessibilityIdentifier("watch-intake-time")
            Button("Use This Time") {
                usesPastTime = true
                page = .coffee
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .buttonStyle(.borderedProminent)
            Button("Coffee") { page = .coffee }
                .frame(minHeight: 44)
        }
    }

    private var coffeeValueInput: some View {
        TextField(editingValue == .caffeine ? "mg" : "mL", value: $numericValue,
                  format: .number.grouping(.never))
            .multilineTextAlignment(.center)
            .monospacedDigit()
            .accessibilityIdentifier("watch-intake-value-input")
    }

    private func coffeeStepButton(increase: Bool, compact: Bool) -> some View {
        Button {
            adjustNumeric(increase ? valueStep : -valueStep)
        } label: {
            HStack(spacing: 2) {
                Image(systemName: increase ? "plus" : "minus")
                if compact { Text(verbatim: String(valueStep)) }
            }
            .font(.body.weight(.semibold))
            .frame(minWidth: 44, maxWidth: compact ? .infinity : 44, minHeight: 44)
            .background(.quaternary, in: Capsule())
        }
        .accessibilityIdentifier(increase ? "watch-intake-value-more" : "watch-intake-value-less")
    }

    private func coffeeValueContent(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(spacing: 4) {
                Text(editingValue == .caffeine
                     ? String(localized: "Caffeine per cup")
                     : String(localized: "Drink volume per cup"))
                Text(verbatim: editingValue == .caffeine ? "mg" : "mL")
                    .foregroundStyle(.secondary)
            }
            .font(.caption.weight(.semibold))
            .accessibilityElement(children: .combine)
            VStack(spacing: 4) {
                if compact { coffeeValueInput }
                HStack(spacing: 6) {
                    coffeeStepButton(increase: false, compact: compact)
                    if !compact { coffeeValueInput }
                    coffeeStepButton(increase: true, compact: compact)
                }
            }
            .buttonStyle(.plain)
            .focusable(true)
            .focused($isCrownFocused)
            .digitalCrownRotation(
                Binding(get: { Double(numericValue) }, set: { numericValue = Int($0.rounded()) }),
                from: 1, through: 9_999, by: 1, sensitivity: .medium,
                isContinuous: false, isHapticFeedbackEnabled: true
            )
            .onAppear { isCrownFocused = true }
            if editingValue == .volume {
                Toggle("Count toward water", isOn: $draftIncludesWater)
                    .accessibilityIdentifier("watch-intake-coffee-water")
            }
            if let errorMessage { errorLabel(errorMessage) }
            Button("Done") { commitCoffeeValue() }
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("watch-intake-value-done")
            if editingValue == .volume, coffeeML != nil {
                Button("No volume") { coffeeML = nil; coffeeIncludesWater = false; page = .coffee }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("watch-intake-volume-clear")
            }
            Button("Cancel") { errorMessage = nil; page = .coffee }
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private var coffeeCupsLabel: some View {
        Group {
            if halfCups == 2 {
                Text("1 cup")
            } else if halfCups.isMultiple(of: 2) {
                Text("\(halfCups / 2, specifier: "%lld") cups")
            } else if halfCups == 1 {
                Text("½ cup")
            } else {
                Text("\(halfCups / 2, specifier: "%lld")½ cups")
            }
        }
        .font(.system(.title2, design: .rounded, weight: .bold))
        .foregroundStyle(.primary)
        .minimumScaleFactor(0.6)
        .lineLimit(1)
        .accessibilityIdentifier("watch-intake-coffee-cups")
    }

    private var favoriteNameContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Favorite name", text: $favoriteName)
                .accessibilityIdentifier("watch-intake-favorite-name")
            if let errorMessage { errorLabel(errorMessage) }
            Button("Save Favorite") { saveFavorite() }
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("watch-intake-favorite-confirm")
            Button("Cancel") { errorMessage = nil; page = .coffee }
                .foregroundStyle(.primary)
                .frame(minHeight: 44)
        }
    }

    private func errorLabel(_ message: String) -> some View {
        Text(message).font(.footnote).foregroundStyle(.orange)
            .accessibilityIdentifier("watch-intake-error")
    }

    private var valueStep: Int { editingValue == .caffeine ? 5 : 25 }

    private func selectCustom(_ kind: IntakeKind) {
        selectedKind = kind
        amount = kind == .water ? 250 : 50
        errorMessage = nil
    }

    private func resetCoffee() {
        coffeeName = ""
        coffeeMG = 0
        coffeeML = nil
        coffeeIncludesWater = false
        halfCups = 2
        if let first = store.favorites.first { selectFavorite(first) }
        consumedAt = Date()
        usesPastTime = false
        errorMessage = nil
    }

    private func selectFavorite(_ serving: CoffeeServing) {
        coffeeName = serving.name ?? ""
        coffeeMG = serving.caffeineMG
        coffeeML = serving.volumeML
        coffeeIncludesWater = serving.includesWater
        halfCups = 2
        errorMessage = nil
    }

    private func editCoffee(_ value: CoffeeValue) {
        editingValue = value
        numericValue = value == .caffeine ? (coffeeMG == 0 ? 100 : coffeeMG) : (coffeeML ?? 250)
        draftIncludesWater = coffeeIncludesWater
        errorMessage = nil
        page = .coffeeValue
    }

    private func adjustNumeric(_ delta: Int) {
        numericValue = max(1, min(9_999, max(1, min(9_999, numericValue)) + delta))
    }

    private func commitCoffeeValue() {
        guard IntakeRecord.amountRange.contains(numericValue) else {
            errorMessage = String(localized: "Check the intake amount")
            return
        }
        if editingValue == .caffeine {
            coffeeMG = numericValue
        } else {
            coffeeML = numericValue
            coffeeIncludesWater = draftIncludesWater
        }
        if coffeeServing().scaled(halfCups: halfCups) == nil { halfCups = 2 }
        errorMessage = nil
        page = .coffee
    }

    private func coffeeServing() -> CoffeeServing {
        CoffeeServing(name: coffeeName.isEmpty ? nil : coffeeName,
                      caffeineMG: coffeeMG, volumeML: coffeeML,
                      includesWater: coffeeIncludesWater)
    }

    private func saveFavorite() {
        let name = favoriteName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            errorMessage = String(localized: "Enter a favorite name")
            return
        }
        guard name.count <= 30, name.utf8.count <= 256 else {
            errorMessage = String(localized: "Use up to 30 characters")
            return
        }
        do {
            let serving = CoffeeServing(name: name, caffeineMG: coffeeMG,
                                        volumeML: coffeeML, includesWater: coffeeIncludesWater)
            try store.saveFavorite(serving)
            coffeeName = name
            errorMessage = nil
            page = .coffee
        } catch {
            errorMessage = String(localized: "Could not save favorite")
        }
    }

    private func saveCoffee() {
        guard let scaled = coffeeServing().scaled(halfCups: halfCups) else {
            errorMessage = String(localized: "Check the coffee amount")
            return
        }
        save(kind: .caffeine, amount: scaled.caffeineMG,
             at: usesPastTime ? consumedAt : Date(),
             coffee: scaled.details)
    }

    private func confirmationContent(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 1 : 4) {
            if let record = savedRecord {
                Label(undone ? "Intake removed" : "Saved on Watch",
                      systemImage: undone ? "arrow.uturn.backward" : "checkmark.circle.fill")
                    .font((compact ? Font.caption2 : .subheadline).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .accessibilityIdentifier("watch-intake-confirmation")
                let timestamp = record.consumedAt.formatted(
                    date: Calendar.current.isDateInToday(record.consumedAt) ? .omitted : .abbreviated,
                    time: .shortened
                )
                let amount = Text("\(record.amount.formatted()) \(record.kind.unit)")
                    .font(compact ? .footnote.bold() : .headline)
                let time = Text(timestamp).font(.caption2).foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        amount
                        Spacer(minLength: 0)
                        time
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        amount
                        time
                    }
                }

                if let coffee = record.coffee, let volume = coffee.volumeML {
                    Group {
                        if coffee.includesWater {
                            Text("\(volume, specifier: "%lld") mL counted toward water")
                        } else {
                            Text("\(volume, specifier: "%lld") mL drink")
                        }
                    }
                    .font(.caption2)
                    .accessibilityIdentifier("watch-intake-coffee-volume-confirmation")
                }

                deliveryLabel(for: record)
                    .font(.caption2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("watch-intake-delivery")

                if !undone {
                    Button {
                        do {
                            try store.undo(id: record.id)
                            undone = true
                            errorMessage = nil
                        } catch {
                            errorMessage = String(localized: "Could not undo intake")
                        }
                    } label: {
                        Text("Undo Intake")
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(.cyan.opacity(0.23), in: RoundedRectangle(cornerRadius: 15))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("watch-intake-undo")
                }

                if store.failedCount > 0 { retryButton }

                Button {
                    errorMessage = nil
                    page = .quick
                } label: {
                    Text("Quick Options")
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(.cyan.opacity(0.23), in: RoundedRectangle(cornerRadius: 15))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("watch-intake-quick-options")
                .padding(.top, undone ? 0 : 12)

                totals(store.summary(on: today))
            }

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .accessibilityIdentifier("watch-intake-error")
            }
        }
    }

    @ViewBuilder
    private func deliveryLabel(for record: IntakeRecord) -> some View {
        switch store.status(for: record.id) {
        case .waiting:
            Text(undone ? "Undo queued for iPhone" : "Waiting for iPhone")
        case .delivered:
            Text(undone ? "Undo synced to iPhone" : "On iPhone")
        case .failed:
            Text("iPhone transfer failed")
        case .review:
            Text("Needs review on iPhone")
        }
    }

    private var retryButton: some View {
        Button("Retry Transfer") { store.retry() }
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("watch-intake-retry")
    }

    private func save(kind: IntakeKind, amount: Int, at date: Date, coffee: CoffeeDetails? = nil) {
        guard page != .confirmation else { return }
        guard IntakeRecord.amountRange.contains(amount) else {
            errorMessage = String(localized: "Check the intake amount")
            return
        }
        guard date <= Date(), date >= (Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()) else {
            errorMessage = String(localized: "Choose a time in the last 30 days")
            return
        }
        do {
            savedRecord = try store.save(kind: kind, amount: amount, consumedAt: date, coffee: coffee)
            undone = false
            errorMessage = nil
            today = Date()
            page = .confirmation
        } catch {
            errorMessage = String(localized: "Could not save intake")
        }
    }
}
