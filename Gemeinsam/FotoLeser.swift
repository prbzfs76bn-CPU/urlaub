import AufraeumerKern
import CoreGraphics
import Foundation
import Photos
import SwiftUI
import Vision
#if os(macOS)
import AppKit
typealias PlattformBild = NSImage
#else
import UIKit
typealias PlattformBild = UIImage
#endif

/// Liest die Fotos-Mediathek über Apples offizielle Schnittstelle (PhotoKit).
/// Löschen geht nur über Apples eigene Rückfrage; gelöschte Fotos liegen 30 Tage unter „Zuletzt gelöscht“.
enum FotoLeser {
    static func erlaubnis() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        return status == .authorized || status == .limited
    }

    static func alleAssets(seit: Date?) -> PHFetchResult<PHAsset> {
        let o = PHFetchOptions()
        o.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        if let seit { o.predicate = NSPredicate(format: "creationDate >= %@", seit as NSDate) }
        return PHAsset.fetchAssets(with: o)
    }

    /// Grundangaben ohne Bildanalyse.
    static func info(_ a: PHAsset) -> FotoInfo {
        FotoInfo(id: a.localIdentifier, datum: a.creationDate, breite: a.pixelWidth, hoehe: a.pixelHeight,
                 istVideo: a.mediaType == .video, dauer: a.duration,
                 istScreenshot: a.mediaSubtypes.contains(.photoScreenshot), istFavorit: a.isFavorite)
    }

    /// Kleines Vorschaubild, synchron (nur im Hintergrund aufrufen). Lädt nichts aus dem Internet.
    static func miniaturSynchron(_ a: PHAsset, kante: CGFloat) -> CGImage? {
        let o = PHImageRequestOptions()
        o.isSynchronous = true
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = false
        var ergebnis: CGImage?
        PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: kante, height: kante),
                                              contentMode: .aspectFit, options: o) { bild, _ in
            ergebnis = bild.flatMap(cgBild)
        }
        return ergebnis
    }

    static func cgBild(_ b: PlattformBild) -> CGImage? {
        #if os(macOS)
        return b.cgImage(forProposedRect: nil, context: nil, hints: nil)
        #else
        return b.cgImage
        #endif
    }

    /// Bildmerkmale (Vision) für den Vergleich ähnlicher Fotos – läuft auf dem Gerät.
    static func merkmale(_ bild: CGImage) -> [Float]? {
        let anfrage = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: bild, options: [:])
        guard (try? handler.perform([anfrage])) != nil,
              let obs = anfrage.results?.first as? VNFeaturePrintObservation else { return nil }
        let n = obs.elementCount
        switch obs.elementType {
        case .float:
            return obs.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self).prefix(n)) }
        case .double:
            return obs.data.withUnsafeBytes { $0.bindMemory(to: Double.self).prefix(n).map { Float($0) } }
        default:
            return nil
        }
    }

    /// Schärfe auf einem 128×128-Graubild.
    static func schaerfe(_ bild: CGImage) -> Double? {
        let k = 128
        var pixel = [UInt8](repeating: 0, count: k * k)
        let ok = pixel.withUnsafeMutableBytes { puffer -> Bool in
            guard let ctx = CGContext(data: puffer.baseAddress, width: k, height: k, bitsPerComponent: 8, bytesPerRow: k,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(bild, in: CGRect(x: 0, y: 0, width: k, height: k))
            return true
        }
        return ok ? Fotoanalyse.schaerfe(grau: pixel, breite: k, hoehe: k) : nil
    }

    /// Legt ein Album an (oder ergänzt ein vorhandenes gleichen Namens). Die Fotos selbst bleiben unverändert.
    /// Löscht Fotos über PhotoKit. macOS/iOS fragen dabei selbst einmal nach;
    /// die Fotos liegen danach 30 Tage im Album „Zuletzt gelöscht“ und lassen sich wiederherstellen.
    static func loeschen(ids: [String]) async throws {
        guard !ids.isEmpty else { return }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.deleteAssets(assets)
        }
    }

    static func album(_ name: String, ids: [String]) async throws {
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        let o = PHFetchOptions()
        o.predicate = NSPredicate(format: "title == %@", name)
        let vorhanden = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: o).firstObject
        try await PHPhotoLibrary.shared().performChanges {
            if let vorhanden {
                PHAssetCollectionChangeRequest(for: vorhanden)?.addAssets(assets)
            } else {
                PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name).addAssets(assets)
            }
        }
    }
}

/// Vorschaubild für die Oberfläche.
struct Miniatur: View {
    let id: String
    var kante: CGFloat = 92
    @State private var bild: Image?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8).fill(Farbe.flaecheHell)
            if let bild { bild.resizable().scaledToFill() } else { ProgressView().controlSize(.small) }
        }
        .frame(width: kante, height: kante)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: id) { bild = await Self.lade(id, kante: kante * 2) }
    }

    static func lade(_ id: String, kante: CGFloat) async -> Image? {
        guard let a = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject else { return nil }
        return await withCheckedContinuation { fertig in
            let o = PHImageRequestOptions()
            o.deliveryMode = .highQualityFormat
            o.resizeMode = .fast
            o.isNetworkAccessAllowed = true
            var erledigt = false
            PHImageManager.default().requestImage(for: a, targetSize: CGSize(width: kante, height: kante),
                                                  contentMode: .aspectFill, options: o) { b, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                guard !erledigt else { return }
                erledigt = true
                #if os(macOS)
                fertig.resume(returning: b.map { Image(nsImage: $0) })
                #else
                fertig.resume(returning: b.map { Image(uiImage: $0) })
                #endif
            }
        }
    }
}
