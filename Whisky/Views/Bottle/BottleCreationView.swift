//
//  BottleCreationView.swift
//  Whisky
//
//  This file is part of Whisky.
//
//  Whisky is free software: you can redistribute it and/or modify it under the terms
//  of the GNU General Public License as published by the Free Software Foundation,
//  either version 3 of the License, or (at your option) any later version.
//
//  Whisky is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
//  without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
//  See the GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License along with Whisky.
//  If not, see https://www.gnu.org/licenses/.
//

import SwiftUI
import WhiskyKit

struct BottleCreationView: View {
    @Binding var newlyCreatedBottleURL: URL?

    @State private var newBottleName: String = ""
    @State private var newBottleVersion: WinVersion = .win10
    @State private var newBottleURL: URL = UserDefaults.standard.url(forKey: "defaultBottleLocation")
        ?? BottleData.defaultBottleDir
    @State private var nameValid: Bool = false
    @State private var locationIssue: BottleLocationValidation.ValidationResult?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            Form {
                Section {
                    TextField("create.field.name", text: $newBottleName, prompt: Text("create.name.prompt"))
                        .focused($nameFocused)
                        .onChange(of: newBottleName) { _, name in
                            nameValid = !name.trimmingCharacters(in: .whitespaces).isEmpty
                        }
                        .accessibilityIdentifier("create.nameField")

                    Picker("create.field.windows", selection: $newBottleVersion) {
                        ForEach(WinVersion.allCases.reversed(), id: \.self) {
                            Text($0.pretty())
                        }
                    }
                } footer: {
                    Text("create.win.footer")
                        .foregroundStyle(.secondary)
                }

                Section {
                    LabeledContent("create.field.location") {
                        HStack(spacing: 8) {
                            Text(newBottleURL.prettyPath())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(newBottleURL.prettyPath())
                            Button("create.choose") { chooseLocation() }
                        }
                    }
                    if let locationIssue {
                        locationWarning(locationIssue)
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)

            HStack {
                Spacer()
                Button("create.cancel") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("create.cancelButton")
                Button("create.create") {
                    submit()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(!nameValid || locationIssue != nil)
                .accessibilityIdentifier("create.createButton")
            }
            .controlSize(.large)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .onSubmit {
            if nameValid { submit() }
        }
        .onAppear { nameFocused = true }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: ViewWidth.medium)
    }

    /// What a bottle is, said once, where someone making their first one
    /// needs it.
    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("create.title.new")
                    .font(.title2.weight(.semibold))
                Text("create.subtitle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .padding(.top, 20)
    }

    private func chooseLocation() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.directoryURL = BottleData.containerDir
        panel.prompt = String(localized: "create.choose.prompt")
        panel.begin { result in
            if result == .OK, let url = panel.urls.first {
                newBottleURL = url
                // Probing here is what makes macOS ask, while the sheet
                // is still up and the request has visible cause.
                locationIssue = validate(url)
            }
        }
    }

    @ViewBuilder
    private func locationWarning(_ issue: BottleLocationValidation.ValidationResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("create.location.problem", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)
            Text(bottleLocationRefusal(issue) ?? "")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if case .accessDenied = issue, let settings = Self.filesAndFoldersSettingsURL {
                    Button("create.location.openPrivacySettings") { openURL(settings) }
                }
                Button("create.location.checkAgain") { locationIssue = validate(newBottleURL) }
            }
        }
        .padding(.vertical, 4)
    }

    private func validate(_ url: URL) -> BottleLocationValidation.ValidationResult? {
        let result = BottleLocationValidation.validate(at: url)
        return result == .valid ? nil : result
    }

    /// Nothing can re-present the consent prompt once it has been answered, so
    /// Settings is the only way back from a refusal.
    private static let filesAndFoldersSettingsURL = URL(
        string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
    )

    func submit() {
        // The default location never passes through the panel, so it is probed
        // here or not at all.
        guard let issue = validate(newBottleURL) else {
            newlyCreatedBottleURL = BottleVM.shared.createNewBottle(
                bottleName: newBottleName,
                winVersion: newBottleVersion,
                bottleURL: newBottleURL
            )
            dismiss()
            return
        }
        locationIssue = issue
    }
}

#Preview {
    BottleCreationView(newlyCreatedBottleURL: .constant(nil))
}

/// The one way to make a bottle: asks what it's for first. Games set up a
/// launcher; anything else gets the plain bottle sheet.
struct NewBottleView: View {
    @Binding var newlyCreatedBottleURL: URL?
    var onSteam: () -> Void
    /// Skips "What's this bottle for?" and opens on the launcher choice,
    /// for places that already know it's for games (the Library).
    var launcherOnly: Bool

    private enum Step { case purpose, games, apps }
    @State private var step: Step

    init(newlyCreatedBottleURL: Binding<URL?>, launcherOnly: Bool = false, onSteam: @escaping () -> Void) {
        _newlyCreatedBottleURL = newlyCreatedBottleURL
        self.launcherOnly = launcherOnly
        self.onSteam = onSteam
        _step = State(initialValue: launcherOnly ? .games : .purpose)
    }
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch step {
        case .apps:
            BottleCreationView(newlyCreatedBottleURL: $newlyCreatedBottleURL)
        case .purpose:
            chooser(title: "What's this bottle for?", back: false) {
                choice("Games", detail: "Install a game launcher and play.", icon: "gamecontroller") {
                    step = .games
                }
                choice("Apps and other programs", detail: "Run any Windows program.", icon: "app.dashed") {
                    step = .apps
                }
            }
        case .games:
            chooser(title: "Which launcher?", back: !launcherOnly) {
                choice("Steam", detail: "Set up Steam and sign in.", icon: "arrow.down.circle") {
                    dismiss()
                    onSteam()
                }
                choice("Epic Games", detail: "Coming Soon", icon: "arrow.down.circle") {}
                    .disabled(true)
            }
        }
    }

    private func chooser(
        title: LocalizedStringKey, back: Bool, @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.weight(.semibold))
            content()
            HStack {
                if back { Button("Back") { step = .purpose } }
                Spacer()
                Button("create.cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .controlSize(.large)
        }
        .padding(20)
        .frame(width: ViewWidth.medium)
    }

    private func choice(
        _ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.title2).frame(width: 32)
                VStack(alignment: .leading) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.bordered)
    }
}
