import SwiftUI
import ActivityKit

struct ContentView: View {
    @State private var activity: Activity<PetAttributes>?

    var body: some View {
        VStack(spacing: 16) {
            Text("Dynamic Island Pet")
                .font(.title.bold())

            Text("Tap Start to pin your sprite to the Dynamic Island (leading side). "
                 + "Use your own frames for the Pokémon look.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            HStack {
                Button("Start Pet") { startPet() }
                    .buttonStyle(.borderedProminent)

                Button("End Pet") { endPet() }
                    .buttonStyle(.bordered)
                    .disabled(activity == nil)
            }

            Text("Tip: Add your frames to the Widget’s asset catalog (e.g., pet_0, pet_1, …).")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    private func startPet() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = PetAttributes(name: "IslandPet")
        let content = PetAttributes.ContentState(
            frameIndex: 0,
            totalFrames: 6,
            frameInterval: 0.5 // seconds per frame; keep modest
        )

        do {
            let act = try Activity.request(
                attributes: attributes,
                content: .init(state: content,
                               staleDate: .distantFuture),
                pushType: nil // no push updates needed
            )
            self.activity = act
        } catch {
            print("Failed to start Live Activity: \(error)")
        }
    }

    private func endPet() {
        Task {
            await activity?.end(nil, dismissalPolicy: .immediate)
            activity = nil
        }
    }
}