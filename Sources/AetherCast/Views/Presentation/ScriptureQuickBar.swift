import SwiftUI

public struct ScriptureQuickBar: View {
    @ObservedObject public var fusion: FusionEngine
    
    @State private var queryText: String = "John 3:16"
    @State private var selectedTranslation: BibleTranslation = .kjv
    @State private var searchResults: [ScriptureVerse] = []
    
    public init(fusion: FusionEngine) {
        self.fusion = fusion
    }
    
    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Header
            HStack {
                Image(systemName: "book.pages.fill")
                    .foregroundColor(BroadcastColors.scriptureGold)
                Text("SCRIPTURE ENGINE & QUICK CITATION")
                    .font(.system(size: 11, weight: .black, design: .monospaced))
                    .foregroundColor(BroadcastColors.textPrimary)
                Spacer()
                
                // Translation Picker
                Picker("Translation", selection: $selectedTranslation) {
                    ForEach(BibleTranslation.allCases) { trans in
                        Text(trans.code).tag(trans)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 160)
                .onChange(of: selectedTranslation) { _, _ in
                    performSearch()
                }
            }
            .padding(.horizontal, 4)
            
            // Search field & Quick Action
            HStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(BroadcastColors.textMuted)
                    TextField("Enter reference (e.g. 'John 3:16', 'Rom 8:28', 'Psalm 23')", text: $queryText)
                        .textFieldStyle(.plain)
                        .foregroundColor(.white)
                        .font(.system(size: 12))
                        .onSubmit {
                            performSearch()
                        }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(BroadcastColors.surfaceBg)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(BroadcastColors.borderMedium, lineWidth: 1)
                )
                
                Button(action: {
                    performSearch()
                }) {
                    Text("Lookup")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(BroadcastColors.scriptureGold)
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            
            // Quick Scripture Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(["John 3:16", "Romans 8:28", "Psalm 23:1-6", "Proverbs 3:5-6", "Isaiah 40:31", "Phil 4:13", "1 Cor 13:4-7"], id: \.self) { ref in
                        Button(action: {
                            queryText = ref
                            performSearch()
                        }) {
                            Text(ref)
                                .font(.system(size: 10, weight: .semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(BroadcastColors.cardBg)
                                .foregroundColor(queryText == ref ? BroadcastColors.scriptureGold : BroadcastColors.textSecondary)
                                .clipShape(Capsule())
                                .overlay(
                                    Capsule()
                                        .stroke(queryText == ref ? BroadcastColors.scriptureGold : BroadcastColors.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            
            // Verse Results / Selected Verse Card
            if !searchResults.isEmpty {
                VStack(spacing: 8) {
                    ForEach(searchResults) { verse in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(verse.referenceDisplay)
                                    .font(.system(size: 11, weight: .black, design: .rounded))
                                    .foregroundColor(BroadcastColors.scriptureGold)
                                
                                Text(verse.text)
                                    .font(.system(size: 12, weight: .regular))
                                    .foregroundColor(.white)
                                    .lineSpacing(3)
                            }
                            
                            Spacer()
                            
                            // "GO LIVE (STREAM + FOH)" Button
                            Button(action: {
                                fusion.presentQuickScripture(verse: verse)
                            }) {
                                HStack(spacing: 4) {
                                    Image(systemName: "bolt.fill")
                                    Text("GO LIVE")
                                }
                                .font(.system(size: 10, weight: .black, design: .monospaced))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(BroadcastColors.programRed)
                                .foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(10)
                        .background(BroadcastColors.surfaceBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(BroadcastColors.borderSubtle, lineWidth: 1)
                        )
                    }
                }
            }
        }
        .padding(12)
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
        
        // Fallback to text search
        self.searchResults = BibleEngine.shared.searchScriptures(text: queryText, translation: selectedTranslation)
    }
}
