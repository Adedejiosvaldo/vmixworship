import SwiftUI

public struct ScriptureQuickBar: View {
    @ObservedObject public var appState: AppState
    
    @State private var queryText: String = "John 3:16"
    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var searchResults: [ScriptureVerse] = []
    
    public init(appState: AppState) {
        self.appState = appState
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Header
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "book.pages.fill")
                        .foregroundColor(BroadcastColors.textSecondary)
                    Text("SCRIPTURE ENGINE")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(BroadcastColors.textPrimary)
                }
                Spacer()
                
                // Translation Picker
                Picker("Translation", selection: $selectedTranslation) {
                    ForEach(BibleTranslation.allCases) { trans in
                        Text(trans.code).tag(trans)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 140)
                .onChange(of: selectedTranslation) { _, _ in
                    performSearch()
                }
            }
            .padding(.horizontal, 4)
            
            // Search field & Lookup button
            HStack(spacing: 6) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                    TextField("Reference (e.g. 'John 3:16', 'Rom 8:28', 'Psalm 23')", text: $queryText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(size: 11))
                        .onSubmit {
                            performSearch()
                        }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .overlay(
                    RoundedRectangle(cornerRadius: 3)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                
                Button(action: {
                    performSearch()
                }) {
                    Text("Lookup")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(BroadcastColors.cardBg)
                        .foregroundColor(BroadcastColors.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            
            // Quick Scripture Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(["John 3:16", "Romans 8:28", "Psalm 23", "Proverbs 3:5-6", "Isaiah 40:31", "Phil 4:13", "1 Cor 13:4-7"], id: \.self) { ref in
                        Button(action: {
                            queryText = ref
                            performSearch()
                        }) {
                            Text(ref)
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(queryText == ref ? BroadcastColors.cardHover : BroadcastColors.cardBg)
                                .foregroundColor(queryText == ref ? .white : BroadcastColors.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 3)
                                        .stroke(queryText == ref ? BroadcastColors.borderBright : BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
            
            // Search Results with direct working action buttons
            if !searchResults.isEmpty {
                VStack(spacing: 6) {
                    ForEach(searchResults) { verse in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verse.referenceDisplay)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(BroadcastColors.textPrimary)
                                
                                Text(verse.text)
                                    .font(.system(size: 11, weight: .regular))
                                    .foregroundColor(BroadcastColors.textSecondary)
                                    .lineLimit(2)
                            }
                            
                            Spacer()
                            
                            HStack(spacing: 4) {
                                // Lower Third Button
                                Button(action: {
                                    appState.projectScriptureLowerThird(verse)
                                }) {
                                    Text("LOWER THIRD")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(BroadcastColors.overlayAmber.opacity(0.85))
                                        .foregroundColor(.black)
                                        .clipShape(RoundedRectangle(cornerRadius: 2))
                                }
                                .buttonStyle(.plain)
                                
                                // Full Screen Button
                                Button(action: {
                                    appState.projectScriptureFullScreen(verse)
                                }) {
                                    Text("FULL SCREEN")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 4)
                                        .background(BroadcastColors.programRed)
                                        .foregroundColor(.white)
                                        .clipShape(RoundedRectangle(cornerRadius: 2))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .overlay(
                            RoundedRectangle(cornerRadius: 3)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
        .padding(10)
        .studioCard()
        .onAppear {
            performSearch()
        }
    }
    
    private func performSearch() {
        if let query = BibleEngine.shared.parseReference(queryText, translation: selectedTranslation) {
            let res = BibleEngine.shared.fetchVerses(query: query)
            if !res.isEmpty {
                self.searchResults = res
                return
            }
        }
        self.searchResults = BibleEngine.shared.searchScriptures(text: queryText, translation: selectedTranslation)
    }
}
