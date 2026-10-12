//
//  RootView.swift
//  ReminderRx
//

import ReminderRxKit
import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(AppRouter.self) private var router
    @Query private var medications: [Medication]
    @Query private var people: [Person]
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage(SettingsView.defaultLowSupplyThresholdKey) private var defaultLowSupplyThreshold = 7
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.classic.rawValue
    @Environment(PurchaseManager.self) private var purchases

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.selectedTab) {
            Tab("Today", systemImage: "checklist", value: AppRouter.Tab.today) {
                TodayView()
            }
            Tab("Medications", systemImage: "pills.fill", value: AppRouter.Tab.medications) {
                MedicationsView()
            }
            Tab("History", systemImage: "chart.bar.fill", value: AppRouter.Tab.history) {
                HistoryView()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(AppTheme.current(themeRaw, isPlus: purchases.isPlus).tint)
        #if DEBUG
        .task {
            router.applyDebugLaunchArguments(medications: medications.sorted { $0.name < $1.name })
            if let name = UserDefaults.standard.string(forKey: "debugPerson"), let person = people.first(where: { $0.name == name }) {
                router.personFilter = .person(person.id)
            }
        }
        .plusPaywall($router.debugPaywall)
        #endif
        .sheet(item: $router.editor) { route in
            MedicationEditorView(model: editorModel(for: route))
        }
        .sheet(isPresented: $router.isShowingSettings) {
            SettingsView()
        }
        .sheet(isPresented: $router.isShowingHealthImport) {
            HealthImportView()
        }
        .fullScreenCover(isPresented: Binding { !hasCompletedOnboarding } set: { hasCompletedOnboarding = !$0 }) {
            OnboardingView(importedCount: LegacyImporter.importedCount) { nextStep in
                hasCompletedOnboarding = true
                guard nextStep != .done else { return }
                Task {
                    // Let the cover finish dismissing before presenting the next sheet.
                    try? await Task.sleep(for: .milliseconds(500))
                    switch nextStep {
                    case .addMedication: router.editor = .new
                    case .importFromHealth: router.isShowingHealthImport = true
                    case .done: break
                    }
                }
            }
        }
    }

    private func editorModel(for route: AppRouter.EditorRoute) -> MedicationEditorModel {
        switch route {
        case .new:
            MedicationEditorModel(
                medication: nil,
                colorIndex: medications.count,
                defaultLowSupplyThreshold: defaultLowSupplyThreshold,
                // Adding while viewing one person's medications assigns it to them.
                person: people.first { router.personFilter == .person($0.id) }
            )
        case .edit(let medication):
            MedicationEditorModel(medication: medication)
        }
    }
}
