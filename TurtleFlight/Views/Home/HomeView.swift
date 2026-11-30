import SwiftUI

struct HomeView: View {
    @StateObject private var characterVM = CharacterViewModel()
    @StateObject private var flightVM = FlightViewModel()
    @StateObject private var missionVM = MissionViewModel()

    @State private var selectedMode: FlightMode?
    @State private var showCharacterSelect = false
    /// True when the user picked Step Goal — pushes StageSelectView before
    /// CharacterSelect so the player explicitly chooses which stage to
    /// fly. Free Flight skips this (no stage to pick) and goes straight
    /// to character select.
    @State private var showStageSelect = false
    /// Drives the first-run onboarding fullScreenCover. Initialised lazily
    /// from persisted state in `.onAppear` so the cover lifecycle plays
    /// nicely with NavigationStack (true → cover dismisses cleanly when
    /// flipped back to false).
    @State private var showOnboarding = false
    /// True while the SettingsView sheet is on screen. Surfaces from the
    /// gear button in the top-right.
    @State private var showSettings = false
    @State private var showAlbum = false
    @State private var showShop = false
    @State private var postcardCount = PostcardAlbum.shared.postcardCount
    /// Phase 2 "Fly now": one tap from Home straight into a Free Flight
    /// with the last character / vehicle / theme. The previous shortest
    /// path was four screens (Mode → Stage → Character → FLY), which is
    /// three too many for a player who opened the app because they were
    /// bored on the bus.
    @State private var showQuickFlight = false
    /// Phase 3: Daily Run / Sky Run launch straight into a Step-Goal
    /// flight with the special stage selected on `missionVM`.
    @State private var showSpecialFlight = false
    #if DEBUG
    @State private var showEffectGallery = false
    #endif
    /// Today's quests (refreshed on appear and after each flight).
    @State private var quests: [Quest] = []
    @State private var streak: Int = 0
    @State private var questToast: String?

    /// Mirror of `AudioManager.shared.isMuted` so the home-screen mute
    /// chip can re-render its glyph each tap. Re-synced when the
    /// SettingsView sheet dismisses (where the player may have toggled
    /// mute via the Audio section) so the icon stays consistent.
    @State private var isMuted: Bool = AudioManager.shared.isMuted
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var compactHeight: Bool { verticalSizeClass == .compact }

    var body: some View {
        NavigationStack {
            ZStack {
                // Sky gradient background
                LinearGradient(
                    colors: [
                        Theme.Color.brandSky,
                        Theme.Color.brandSky.opacity(0.6),
                        Color.white.opacity(0.3)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()

                // Top-right controls: mute toggle + settings gear. Two
                // circular `.ultraThinMaterial` chips inside the safe
                // area. The mute toggle lives outside Settings because
                // App Review reasonably expects one-tap mute on a
                // music-playing kids game; a 3-tap path (gear →
                // Settings → Audio → Mute) reads as hidden.
                VStack {
                    HStack(spacing: Theme.Spacing.s) {
                        Spacer()
                        Button {
                            AudioManager.shared.toggleMute()
                            isMuted = AudioManager.shared.isMuted
                        } label: {
                            Image(systemName: isMuted
                                  ? "speaker.slash.fill"
                                  : "speaker.wave.2.fill")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundColor(Theme.Color.textPrimary)
                                .padding(Theme.Spacing.s + 2)
                                .background(
                                    Circle().fill(.ultraThinMaterial)
                                )
                        }
                        .accessibilityLabel(L10n.t("a11y.mute.label"))
                        .accessibilityValue(isMuted
                                            ? L10n.t("a11y.mute.value.muted")
                                            : L10n.t("a11y.mute.value.unmuted"))
                        .accessibilityHint(isMuted
                                           ? L10n.t("a11y.mute.hint.unmute")
                                           : L10n.t("a11y.mute.hint.mute"))

                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(Theme.Color.textPrimary)
                                .padding(Theme.Spacing.s + 2)
                                .background(
                                    Circle().fill(.ultraThinMaterial)
                                )
                        }
                        .accessibilityLabel(L10n.t("a11y.settings.label"))
                        .accessibilityHint(L10n.t("a11y.settings.hint"))
                    }
                    .padding(.horizontal, Theme.Spacing.l)
                    .padding(.top, Theme.Spacing.s)
                    Spacer()
                }
                .deviceCanvas()

                // A landscape iPhone is ~390pt tall: stacked in one
                // column the mode cards and sensitivity row sat below the
                // fold, so compact height uses two columns and shows
                // everything at once. iPad keeps the single column. The
                // ScrollView only moves when Dynamic Type makes it need to.
                GeometryReader { geo in
                    ScrollView(.vertical, showsIndicators: false) {
                        Group {
                            // iPads land here too: the device canvas is
                            // ~580-640pt tall, and the single column
                            // needs ~880pt.
                            if compactHeight || geo.size.height < 900 {
                                VStack(spacing: Theme.Spacing.s) {
                                    HStack(alignment: .center, spacing: Theme.Spacing.l) {
                                        VStack(spacing: Theme.Spacing.m) {
                                            titleBlock
                                            cameoBlock
                                            quickFlyButton
                                            specialCoursesRow
                                        }
                                        .frame(maxWidth: .infinity)
                                        VStack(spacing: Theme.Spacing.m) {
                                            modeRow
                                            sensitivityBlock
                                        }
                                        .frame(maxWidth: .infinity)
                                        // Clear of the mute / settings buttons.
                                        .padding(.top, 40)
                                    }
                                    .frame(maxHeight: .infinity)
                                    questBlock
                                    statsRow
                                }
                            } else {
                                VStack(spacing: Theme.Spacing.xl) {
                                    titleBlock
                                    cameoBlock
                                    quickFlyButton
                                    specialCoursesRow
                                    questBlock
                                    Spacer(minLength: 0)
                                    modeRow
                                    sensitivityBlock
                                    Spacer(minLength: 0)
                                    statsRow
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: geo.size.height)
                    }
                }
                .deviceCanvas()
            }
            .navigationDestination(isPresented: $showCharacterSelect) {
                CharacterSelectView(
                    characterVM: characterVM,
                    flightVM: flightVM,
                    missionVM: missionVM,
                    flightMode: selectedMode ?? .freePlay
                )
            }
            .navigationDestination(isPresented: $showStageSelect) {
                StageSelectView(
                    characterVM: characterVM,
                    flightVM: flightVM,
                    missionVM: missionVM
                )
            }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView(onFinish: { showOnboarding = false })
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showEffectGallery) {
            EffectGalleryView()
        }
        #endif
        .fullScreenCover(isPresented: $showQuickFlight, onDismiss: refreshRetention) {
            FlightView(
                flightVM: flightVM,
                missionVM: missionVM,
                character: characterVM.selectedCharacter,
                vehicle: characterVM.selectedVehicle,
                flightMode: .freePlay,
                mapTheme: characterVM.selectedMapTheme
            )
        }
        .fullScreenCover(isPresented: $showSpecialFlight, onDismiss: {
            missionVM.returnToSelect()
            refreshRetention()
        }) {
            FlightView(
                flightVM: flightVM,
                missionVM: missionVM,
                character: characterVM.selectedCharacter,
                vehicle: characterVM.selectedVehicle,
                flightMode: .stepGoal,
                mapTheme: characterVM.selectedMapTheme
            )
        }
        .sheet(isPresented: $showAlbum) {
            PostcardAlbumView(isPresented: $showAlbum, missionVM: missionVM)
        }
        .sheet(isPresented: $showShop) {
            ShopView(isPresented: $showShop, missionVM: missionVM,
                     character: characterVM.selectedCharacter)
        }
        .sheet(isPresented: $showSettings, onDismiss: {
            // SettingsView's Audio section may have flipped mute via its
            // own toggle / volume sliders. Re-sync the home-screen icon
            // so the speaker glyph reflects the latest state.
            isMuted = AudioManager.shared.isMuted
        }) {
            SettingsView(
                isPresented: $showSettings,
                missionVM: missionVM,
                onReplayOnboarding: {
                    // Tear down the SettingsView before re-presenting
                    // onboarding — overlapping sheet/cover lifecycles on
                    // iOS 16 occasionally lose touches. The async hop
                    // gives SwiftUI a runloop to dismiss cleanly.
                    showSettings = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        var state = OnboardingState.load()
                        state.completed = false
                        state.save()
                        showOnboarding = true
                    }
                }
            )
        }
        .onAppear {
            characterVM.load()
            flightVM.load()
            missionVM.load()
            refreshRetention()
            if missionVM.progress.cloudSyncEnabled {
                CloudSync.shared.onRemoteProgress = { remote in
                    missionVM.acceptRemoteProgress(remote)
                }
                // CloudSync asks on main (start + its .main notification).
                CloudSync.shared.start(local: { MainActor.assumeIsolated { missionVM.progress } })
            }
            #if DEBUG
            if ScreenshotDirector.isActive {
                runScreenshotScene()
                return
            }
            #endif
            // Show onboarding on first launch only.
            if !OnboardingState.load().completed {
                showOnboarding = true
            }
        }
    }


    // MARK: - Home sections

    @ViewBuilder private var titleBlock: some View {
        // Title
        VStack(spacing: Theme.Spacing.s) {
            Text("Turtle Flight")
                .font(Theme.Typography.displayLarge)
                .foregroundColor(Theme.Color.textPrimary)

            Text(L10n.t("home.subtitle"))
                .font(.system(.body, design: .rounded).weight(.medium))
                .foregroundColor(Theme.Color.textPrimary.opacity(0.7))
                .multilineTextAlignment(.center)
        }
        .padding(.top, compactHeight ? Theme.Spacing.xs : Theme.Spacing.xl)
    }

    @ViewBuilder private var cameoBlock: some View {
        // Currently-selected character cameo. Surfaces the
        // identity the player will fly with the next time
        // they tap a mode — until this chip existed, the
        // home screen never showed *who* you were going to
        // be, only what you were going to do.
        SelectedCharacterCameo(
            character: characterVM.selectedCharacter,
            masteryLevel: missionVM.progress.masteryLevel(for: characterVM.selectedCharacter)
        )
    }

    @ViewBuilder private var quickFlyButton: some View {
        // Fly now — the primary action.
        Button {
            AudioManager.shared.playButtonTap()
            showQuickFlight = true
        } label: {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 20, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.t("home.quickFly.title"))
                        .font(Theme.Typography.button)
                    Text(L10n.format("home.quickFly.subtitle",
                                     characterVM.selectedCharacter.config.name))
                        .font(Theme.Typography.caption)
                        .opacity(0.8)
                }
            }
            .foregroundColor(Theme.Color.textOnDark)
            .padding(.horizontal, Theme.Spacing.xl)
            .padding(.vertical, Theme.Spacing.m)
            .background(
                Capsule()
                    .fill(Theme.Color.boostOrange)
                    .shadow(color: Theme.Color.boostOrange.opacity(0.45), radius: 10, y: 4)
            )
        }
        .accessibilityLabel(L10n.t("home.quickFly.title"))
        .accessibilityHint(L10n.t("a11y.home.quickFly.hint"))
    }

    @ViewBuilder private var specialCoursesRow: some View {
        // Daily Run + Sky Run — the two "why open the app
        // today" hooks, side by side under Fly now.
        HStack(spacing: Theme.Spacing.m) {
            SpecialCourseButton(
                title: L10n.t("daily.title"),
                subtitle: dailySubtitle,
                icon: "calendar.badge.clock",
                color: Theme.Color.brandPrimary
            ) {
                AudioManager.shared.playButtonTap()
                characterVM.save()
                missionVM.selectDailyRun()
                showSpecialFlight = true
            }
            .accessibilityHint(L10n.t("a11y.daily.hint"))

            SpecialCourseButton(
                title: L10n.t("endless.title"),
                subtitle: endlessSubtitle,
                icon: "infinity",
                color: Color(hex: 0x6C5CE7)
            ) {
                AudioManager.shared.playButtonTap()
                characterVM.save()
                missionVM.selectEndless()
                showSpecialFlight = true
            }
            .accessibilityHint(L10n.t("a11y.endless.hint"))
        }
    }

    @ViewBuilder private var questBlock: some View {
        // Quests + streak strip
        QuestStrip(quests: quests, streak: streak) { quest in
            let stars = QuestTracker.shared.claim(quest.id)
            if stars > 0 {
                missionVM.addBonusStars(stars)
                questToast = L10n.format("quest.claimed.format", stars)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    withAnimation { questToast = nil }
                }
            }
            quests = QuestTracker.shared.todaysQuests()
        }
        if let questToast {
            Text(questToast)
                .font(Theme.Typography.label)
                .foregroundColor(Theme.Color.textOnDark)
                .padding(.horizontal, Theme.Spacing.m)
                .padding(.vertical, Theme.Spacing.xs + 2)
                .background(Capsule().fill(Theme.Color.starGold.opacity(0.85)))
                .transition(.opacity)
        }
    }

    @ViewBuilder private var modeRow: some View {
        // Mode Selection
        HStack(spacing: Theme.Spacing.xl) {
            ModeButton(
                title: L10n.t("flight.mode.freePlay"),
                subtitle: L10n.t("flight.mode.freePlay.subtitle"),
                icon: "cloud.sun.fill",
                color: Theme.Color.brandSky
            ) {
                selectedMode = .freePlay
                showCharacterSelect = true
            }
            .accessibilityLabel(L10n.t("flight.mode.freePlay"))
            .accessibilityHint(L10n.t("a11y.mode.freePlay.hint"))

            ModeButton(
                title: L10n.t("flight.mode.stepGoal"),
                // Pre-progress players see a literal mission
                // count ("5 missions") so the chip reads as a
                // promise of content rather than a cryptic
                // "0/15". Once they earn any star the chip
                // flips to the running score. The total cap
                // stays dynamic via `stages.count * 3`.
                subtitle: missionVM.progress.totalStars > 0
                    ? "\(missionVM.progress.totalStars)/\(RouteCatalog.allCourses.count * 3)★"
                    : L10n.format("flight.mode.stepGoal.subtitle.firstRun", RouteCatalog.allCourses.count),
                icon: "target",
                // brandPrimary (Turbo mint) so the button
                // doesn't compete with the star-gold colour
                // used for actual rewards across the HUD.
                color: Theme.Color.brandPrimary
            ) {
                selectedMode = .stepGoal
                // Step Goal goes through StageSelect first so
                // the player explicitly picks which stage to
                // fly. CharacterSelect is then pushed from
                // inside StageSelect.
                showStageSelect = true
            }
            .accessibilityLabel(L10n.t("flight.mode.stepGoal"))
            .accessibilityHint(L10n.t("a11y.mode.stepGoal.hint"))
        }
    }

    @ViewBuilder private var sensitivityBlock: some View {
        // Sensitivity Selection
        VStack(spacing: compactHeight ? Theme.Spacing.xs : Theme.Spacing.m) {
            Text(L10n.t("home.sensitivity.label"))
                .font(compactHeight ? Theme.Typography.label : Theme.Typography.bodyLarge)
                .foregroundColor(Theme.Color.textPrimary.opacity(0.7))

            HStack(spacing: Theme.Spacing.m) {
                ForEach(SensitivityLevel.allCases, id: \.self) { level in
                    SensitivityButton(
                        level: level,
                        isSelected: flightVM.sensitivityLevel == level
                    ) {
                        flightVM.sensitivityLevel = level
                    }
                    .accessibilityLabel(L10n.t("a11y.sensitivity.\(level.rawValue).label"))
                    .accessibilityHint(L10n.t("a11y.sensitivity.hint"))
                    .accessibilityAddTraits(flightVM.sensitivityLevel == level ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
    }

    @ViewBuilder private var statsRow: some View {
        // Stats
        HStack {
            Button {
                AudioManager.shared.playButtonTap()
                showAlbum = true
            } label: {
                Label("\(L10n.t("home.album.title")) \(postcardCount)/\(PostcardAlbum.totalPostcards)",
                      systemImage: "photo.on.rectangle.angled")
                    .foregroundColor(Theme.Color.textPrimary)
                    .padding(.horizontal, Theme.Spacing.s + 2)
                    .padding(.vertical, Theme.Spacing.xs + 1)
                    .background(Capsule().fill(.ultraThinMaterial))
            }
            .accessibilityHint(L10n.t("a11y.album.hint"))
            Button {
                AudioManager.shared.playButtonTap()
                showShop = true
            } label: {
                Label("⭐ \(missionVM.progress.starBalance)  \(characterVM.selectedCharacter.treatEmoji) \(missionVM.progress.treatBalance(characterVM.selectedCharacter))",
                      systemImage: "bag.fill")
                    .foregroundColor(Theme.Color.textPrimary)
                    .padding(.horizontal, Theme.Spacing.s + 2)
                    .padding(.vertical, Theme.Spacing.xs + 1)
                    .background(Capsule().fill(.ultraThinMaterial))
            }
            .accessibilityLabel(L10n.t("shop.title"))
            .accessibilityValue(L10n.format("shop.wallet.a11y", missionVM.progress.starBalance))

            Label(
                L10n.format("home.stats.bestStars", missionVM.progress.bestFreeFlightStars),
                systemImage: "star.fill"
            )
            .foregroundColor(Theme.Color.starGold)

            Text("|")
                .foregroundColor(.gray)

            Label(
                L10n.format("home.stats.flightTime", missionVM.progress.totalFlightTime.mmss),
                systemImage: "clock"
            )
            .foregroundColor(Theme.Color.hudCyan)
        }
        .font(Theme.Typography.label)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.bottom, compactHeight ? Theme.Spacing.s : Theme.Spacing.xxl)
    }

    #if DEBUG
    /// App Store screenshot mode (see `ScreenshotDirector`).
    private func runScreenshotScene() {
        guard let scene = ScreenshotDirector.scene else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            switch scene {
            case .home:
                break
            case .characters:
                selectedMode = .freePlay
                showCharacterSelect = true
            case .stages:
                selectedMode = .stepGoal
                showStageSelect = true
            case .daily, .dailyResult:
                missionVM.selectDailyRun()
                showSpecialFlight = true
            case .skyrun, .soak:
                missionVM.selectEndless()
                showSpecialFlight = true
            case .settings:
                showSettings = true
            case .album:
                showAlbum = true
            case .shop:
                showShop = true
            case .briefing:
                missionVM.selectCourse(10)
                selectedMode = .stepGoal
                showCharacterSelect = true
            case .onboarding:
                showOnboarding = true
            case .freeflight, .tour, .freeflightResult, .soakFree:
                showQuickFlight = true
            case .stage:
                missionVM.selectStage(0)
                showSpecialFlight = true
            case .stageResult:
                missionVM.selectCourseIgnoringLock(ScreenshotDirector.stageIndex)
                showSpecialFlight = true
            case .effects:
                showEffectGallery = true
            case .pause:
                missionVM.selectDailyRun()
                showSpecialFlight = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
                    flightVM.pauseFlight()
                }
            }
        }
    }
    #endif

    // MARK: - Phase 3 helpers

    private func refreshRetention() {
        quests = QuestTracker.shared.todaysQuests()
        postcardCount = PostcardAlbum.shared.postcardCount
        streak = Analytics.shared.currentStreak()
    }

    private var dailySubtitle: String {
        if let best = missionVM.todaysDailyBest() {
            return L10n.format("daily.subtitle.best", best.score ?? 0)
        }
        return L10n.t("daily.subtitle.new")
    }

    private var endlessSubtitle: String {
        if let best = missionVM.progress.endlessBest {
            return L10n.format("endless.subtitle.best", best.ringsCompleted)
        }
        return L10n.t("endless.subtitle.new")
    }
}

// MARK: - Special course button (Daily Run / Sky Run)

private struct SpecialCourseButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.s) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(Theme.Typography.labelSmall)
                    Text(subtitle)
                        .font(Theme.Typography.microLabel)
                        .opacity(0.85)
                        .lineLimit(1)
                }
            }
            .foregroundColor(Theme.Color.textOnDark)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.s)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.m)
                    .fill(color)
                    .shadow(color: color.opacity(0.35), radius: 6, y: 3)
            )
        }
        .accessibilityLabel("\(title). \(subtitle)")
    }
}

// MARK: - Quest strip

/// Today's three quests + the day streak. Tapping a completed quest
/// claims its bonus stars.
private struct QuestStrip: View {
    let quests: [Quest]
    let streak: Int
    let onClaim: (Quest) -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            if streak > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "flame.fill")
                        .foregroundColor(Theme.Color.boostOrange)
                    Text(streak == 1 ? L10n.t("streak.format.one") : L10n.format("streak.format", streak))
                        .font(Theme.Typography.labelSmall)
                        .foregroundColor(Theme.Color.textPrimary)
                }
                .padding(.horizontal, Theme.Spacing.s + 2)
                .padding(.vertical, Theme.Spacing.xs + 1)
                .background(Capsule().fill(.ultraThinMaterial))
                .accessibilityLabel(streak == 1 ? L10n.t("a11y.streak.format.one") : L10n.format("a11y.streak.format", streak))
            }
            ForEach(quests) { quest in
                Button {
                    if quest.isComplete && !quest.claimed { onClaim(quest) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: quest.claimed
                              ? "checkmark.seal.fill"
                              : (quest.isComplete ? "gift.fill" : "circle.dashed"))
                            .foregroundColor(quest.isComplete ? Theme.Color.starGold : Theme.Color.textPrimary.opacity(0.6))
                        Text(questLabel(quest))
                            .font(Theme.Typography.microLabel)
                            .foregroundColor(Theme.Color.textPrimary)
                            .lineLimit(1)
                        Text("\(quest.progress)/\(quest.target)")
                            .font(Theme.Typography.microLabel)
                            .foregroundColor(Theme.Color.textPrimary.opacity(0.6))
                    }
                    .padding(.horizontal, Theme.Spacing.s + 2)
                    .padding(.vertical, Theme.Spacing.xs + 1)
                    .background(
                        Capsule().fill(quest.claimed
                                       ? Theme.Color.easyGreen.opacity(0.25)
                                       : (quest.isComplete ? Theme.Color.starGold.opacity(0.3) : Color.white.opacity(0.35)))
                    )
                }
                .disabled(!quest.isComplete || quest.claimed)
                .accessibilityLabel(L10n.format("a11y.quest.format", questLabel(quest), quest.progress, quest.target))
                .accessibilityHint(quest.isComplete && !quest.claimed ? L10n.t("a11y.quest.claim.hint") : "")
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
    }

    private func questLabel(_ quest: Quest) -> String {
        if quest.kind == .flyCharacter, let character = quest.character {
            return L10n.format("quest.flyCharacter.format", character.config.name)
        }
        return L10n.format(quest.kind.l10nKey, quest.target)
    }
}

// MARK: - Subviews

struct ModeButton: View {
    let title: String
    let subtitle: String
    let icon: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.s) {
                Image(systemName: icon)
                    .font(.system(size: 28))
                Text(title)
                    .font(Theme.Typography.button)
                Text(subtitle)
                    .font(Theme.Typography.caption)
                    .opacity(0.7)
            }
            .foregroundColor(Theme.Color.textOnDark)
            .frame(width: 140, height: 120)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.l)
                    .fill(color)
                    .shadow(color: color.opacity(0.4), radius: 8, y: 4)
            )
        }
    }
}

struct SensitivityButton: View {
    let level: SensitivityLevel
    let isSelected: Bool
    let action: () -> Void

    private var color: Color {
        switch level {
        case .easy:   return Theme.Color.easyGreen
        case .normal: return Theme.Color.normalYellow
        case .expert: return Theme.Color.expertRed
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: Theme.Spacing.xs) {
                Text(level.emoji)
                    .font(.system(size: 20))
                Text(level.displayName)
                    .font(Theme.Typography.caption)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.s)
                    .fill(isSelected ? color : Color.gray.opacity(0.2))
            )
            .foregroundColor(isSelected ? Theme.Color.textOnDark : Theme.Color.textPrimary)
        }
    }
}

// MARK: - Selected Character Cameo

/// Shows the currently-selected character on Home so the player sees
/// *who* they'll fly with the next time they pick a mode. Before this
/// chip existed, the home screen never surfaced character identity —
/// the only place the choice was visible was inside CharacterSelectView
/// itself. Adds a small "you are X" reinforcement to every visit.
///
/// Tap target is the chip itself: 44pt minimum tappable area satisfied
/// by the padded HStack. No tap action is wired right now (taps would
/// need a mode pre-selection); the chip is purely informational.
private struct SelectedCharacterCameo: View {
    let character: CharacterType
    var masteryLevel: Int = 1

    var body: some View {
        HStack(spacing: Theme.Spacing.s) {
            Image("\(character.assetPrefix)_icon")
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 36, height: 36)
                .clipShape(Circle())
                .background(
                    Circle().fill(.ultraThinMaterial)
                )

            VStack(alignment: .leading, spacing: 0) {
                Text(L10n.t("home.cameo.label"))
                    .font(Theme.Typography.microLabel)
                    .foregroundColor(Theme.Color.textPrimary.opacity(0.55))
                HStack(spacing: Theme.Spacing.xs) {
                    Text(character.config.name)
                        .font(Theme.Typography.label)
                        .foregroundColor(Theme.Color.textPrimary)
                    Text(L10n.format("mastery.level.format", masteryLevel))
                        .font(Theme.Typography.microLabel)
                        .foregroundColor(Theme.Color.textOnDark)
                        .padding(.horizontal, Theme.Spacing.xs + 1)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.Color.brandPrimary))
                    Text(L10n.t(CharacterMastery.titleKey(for: masteryLevel)))
                        .font(Theme.Typography.microLabel)
                        .foregroundColor(Theme.Color.textPrimary.opacity(0.6))
                }
            }
        }
        .padding(.horizontal, Theme.Spacing.m)
        .padding(.vertical, Theme.Spacing.s - 2)
        .background(
            Capsule().fill(.ultraThinMaterial)
        )
        // Re-identify on character change so the icon refresh triggers
        // a transition rather than swapping in place.
        .id(character)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L10n.format("a11y.home.cameo.format", character.config.name))
    }
}

#Preview {
    HomeView()
}
