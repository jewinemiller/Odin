import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "globe.europe.africa.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            Text("Odin")
                .font(.largeTitle.bold())
            Text("Fantasy world builder — coming soon")
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
