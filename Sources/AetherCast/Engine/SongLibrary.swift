import Foundation

public final class SongLibrary: Sendable {
    public static let shared = SongLibrary()
    
    public let defaultSongs: [Song]
    
    public init() {
        var songs: [Song] = []
        
        // 1. Way Maker
        songs.append(Song(
            title: "Way Maker",
            author: "Osinachi Kalu Okoro Egbu (Sinach)",
            key: "E",
            tempo: 68,
            ccliNumber: "7115744",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "You are here, moving in our midst\nI worship You, I worship You\nYou are here, working in this place\nI worship You, I worship You"),
                SongSection(type: .chorus, number: 1, lyrics: "(You are) Way Maker, Miracle Worker\nPromise Keeper, Light in the darkness\nMy God, that is who You are"),
                SongSection(type: .verse, number: 2, lyrics: "You are here, touching every heart\nI worship You, I worship You\nYou are here, healing every heart\nI worship You, I worship You"),
                SongSection(type: .bridge, number: 1, lyrics: "Even when I don't see it, You're working\nEven when I don't feel it, You're working\nYou never stop, You never stop working\nYou never stop, You never stop working"),
                SongSection(type: .tag, number: 1, lyrics: "That is who You are\nThat is who You are\nThat is who You are\nMy God, that is who You are")
            ],
            defaultBackgroundMotionIndex: 0
        ))
        
        // 2. 10,000 Reasons (Bless The Lord)
        songs.append(Song(
            title: "10,000 Reasons (Bless The Lord)",
            author: "Matt Redman / Jonas Myrin",
            key: "G",
            tempo: 73,
            ccliNumber: "6016351",
            sections: [
                SongSection(type: .chorus, number: 1, lyrics: "Bless the Lord, O my soul, O my soul\nWorship His holy name\nSing like never before, O my soul\nI'll worship Your holy name"),
                SongSection(type: .verse, number: 1, lyrics: "The sun comes up, it's a new day dawning\nIt's time to sing Your song again\nWhatever may pass, and whatever lies before me\nLet me be singing when the evening comes"),
                SongSection(type: .verse, number: 2, lyrics: "You're rich in love, and You're slow to anger\nYour name is great, and Your heart is kind\nFor all Your goodness I will keep on singing\nTen thousand reasons for my heart to find"),
                SongSection(type: .verse, number: 3, lyrics: "And on that day when my strength is failing\nThe end draws near and my time has come\nStill my soul will sing Your praise unending\nTen thousand years and then forevermore")
            ],
            defaultBackgroundMotionIndex: 2
        ))
        
        // 3. Goodness of God
        songs.append(Song(
            title: "Goodness of God",
            author: "Jenn Johnson / Ed Cash / Jason Ingram",
            key: "Ab",
            tempo: 70,
            ccliNumber: "7117726",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "I love You Lord, for Your mercy never fails me\nAll my days I've been held in Your hands\nFrom the moment that I wake up until I lay my head\nOh, I will sing of the goodness of God"),
                SongSection(type: .chorus, number: 1, lyrics: "'Cause all my life You have been faithful\nAnd all my life You have been so, so good\nWith every breath that I am able\nOh, I will sing of the goodness of God"),
                SongSection(type: .verse, number: 2, lyrics: "I love Your voice, You have led me through the fire\nIn darkest night You are close like no other\nI've known You as a father, I've known You as a friend\nAnd I have lived in the goodness of God"),
                SongSection(type: .bridge, number: 1, lyrics: "Your goodness is running after, it's running after me\nYour goodness is running after, it's running after me\nWith my life laid down, I'm surrendered now\nI give You everything\nYour goodness is running after, it's running after me")
            ],
            defaultBackgroundMotionIndex: 1
        ))
        
        // 4. Amazing Grace (My Chains Are Gone)
        songs.append(Song(
            title: "Amazing Grace (My Chains Are Gone)",
            author: "John Newton / Chris Tomlin / Louie Giglio",
            key: "E",
            tempo: 64,
            ccliNumber: "4768151",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "Amazing grace, how sweet the sound\nThat saved a wretch like me\nI once was lost, but now I'm found\nWas blind, but now I see"),
                SongSection(type: .verse, number: 2, lyrics: "'Twas grace that taught my heart to fear\nAnd grace my fears relieved\nHow precious did that grace appear\nThe hour I first believed"),
                SongSection(type: .chorus, number: 1, lyrics: "My chains are gone, I've been set free\nMy God, my Savior has ransomed me\nAnd like a flood His mercy reigns\nUnending love, amazing grace"),
                SongSection(type: .verse, number: 3, lyrics: "The Lord has promised good to me\nHis word my hope secures\nHe will my shield and portion be\nAs long as life endures")
            ],
            defaultBackgroundMotionIndex: 3
        ))
        
        // 5. What A Beautiful Name
        songs.append(Song(
            title: "What A Beautiful Name",
            author: "Ben Fielding / Brooke Ligertwood",
            key: "D",
            tempo: 68,
            ccliNumber: "7068424",
            sections: [
                SongSection(type: .verse, number: 1, lyrics: "You were the Word at the beginning\nOne with God the Lord Most High\nYour hidden glory in creation\nNow revealed in You our Christ"),
                SongSection(type: .chorus, number: 1, lyrics: "What a beautiful Name it is, what a beautiful Name it is\nThe Name of Jesus Christ my King\nWhat a beautiful Name it is, nothing compares to this\nWhat a beautiful Name it is, the Name of Jesus"),
                SongSection(type: .bridge, number: 1, lyrics: "Death could not hold You, the veil tore before You\nYou silence the boast of sin and grave\nThe heavens are roaring the praise of Your glory\nFor You are raised to life again")
            ],
            defaultBackgroundMotionIndex: 0
        ))
        
        self.defaultSongs = songs
    }
}
