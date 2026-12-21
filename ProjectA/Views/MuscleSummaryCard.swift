import SwiftUI

struct MuscleSummaryCard: View {
    @EnvironmentObject var store: DataStore
    let title: String
    let exercises: [String]
    var directPrimary: [String]? = nil
    var directSecondary: [String] = []

    var body: some View {
        let groups = muscles
        VStack(alignment:.leading,spacing:12) {
            Label(title,systemImage:"chart.bar.xaxis").font(.headline)
            if !groups.primary.isEmpty {
                group(tr("Основные","Primary"),groups.primary,.mint)
            }
            if !groups.secondary.isEmpty {
                group(tr("Помогают","Secondary"),groups.secondary,.orange)
            }
        }
        .frame(maxWidth:.infinity,alignment:.leading)
        .card()
    }
    private func group(_ label:String,_ values:[String],_ color:Color) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(.caption.weight(.bold)).foregroundStyle(color)
            Text(values.map(localizedContent).joined(separator:" · ")).font(.subheadline).fixedSize(horizontal:false,vertical:true)
        }
    }

    private var muscles: (primary: [String], secondary: [String]) {
        if let d = directPrimary { return (d, directSecondary.filter { !d.contains($0) }) }
        var prim: [String] = []
        var sec: [String] = []
        for id in exercises {
            guard let e = store.library[id] else { continue }
            for m in e.primary where !prim.contains(m) { prim.append(m) }
        }
        for id in exercises {
            guard let e = store.library[id] else { continue }
            for m in e.secondary where !prim.contains(m) && !sec.contains(m) { sec.append(m) }
        }
        return (prim, sec)
    }

}
