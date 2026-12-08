import SwiftUI

struct PlayerThumb: View {
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    let playerID: Int
    let name: String
    var imageID: Int? = nil
    var width: CGFloat = 34
    var height: CGFloat = 38

    var body: some View {
        Group {
            if let image = avatars.image(for: playerID, assets: assets) ?? imageID.flatMap({ assets.playerImageByCode($0) }) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width / 0.6, alignment: .top)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else {
                Text(String(name.prefix(1)))
                    .font(.system(size: min(width, height) * 0.44, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: width, height: height)
                    .background(Theme.active)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityHidden(true)
    }
}

struct LibraryPlayerThumb: View {
    @EnvironmentObject private var assets: AssetLibrary
    let name: String
    let imageID: Int?
    var width: CGFloat = 34
    var height: CGFloat = 38

    var body: some View {
        Group {
            if let imageID, let image = assets.playerImageByCode(imageID) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width / 0.6, alignment: .top)
                    .frame(width: width, height: height, alignment: .top)
                    .clipped()
            } else {
                Text(String(name.prefix(1)))
                    .font(.system(size: min(width, height) * 0.44, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: width, height: height)
                    .background(Theme.active)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .accessibilityHidden(true)
    }
}

struct PlayerCard: View {
    @EnvironmentObject private var assets: AssetLibrary
    @EnvironmentObject private var avatars: AvatarStore
    let playerID: Int
    let name: String
    var imageID: Int? = nil
    var width: CGFloat = 64

    private var height: CGFloat { width * 539 / 400 }

    var body: some View {
        Group {
            if let image = avatars.image(for: playerID, assets: assets) ?? imageID.flatMap({ assets.playerImageByCode($0) }) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
            } else {
                Text(String(name.prefix(1)))
                    .font(.system(size: width * 0.36, weight: .bold))
                    .foregroundStyle(Theme.mint)
                    .frame(width: width, height: height)
                    .background(Theme.active)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}
