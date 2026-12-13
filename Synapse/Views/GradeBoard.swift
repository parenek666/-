import SwiftUI
import WebKit

enum GradeMath {
    static func mean(_ points: [GradePoint]) -> String {
        guard !points.isEmpty else { return "—" }
        return String(format:"%.2f",Double(points.reduce(0) { $0 + $1.value }) / Double(points.count)).replacingOccurrences(of:".",with:",")
    }
    static func parse(_ rows:[[String]]) -> [TermResult] {
        var labels = [Int:String]()
        var subjectIndex = 0
        var results = [TermResult]()
        for row in rows {
            let cells = row.map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
            if let i = cells.firstIndex(where:{ $0.lowercased().contains("предмет") || $0.lowercased().contains("дисциплин") }) {
                subjectIndex = i
                labels = [:]
                for (j,name) in cells.enumerated() where j > i {
                    let v = name.lowercased()
                    if ["четв","трим","полуг","год","итог","экзам","семестр","аттестат"].contains(where:{v.contains($0)}) && !v.contains("средн") {
                        labels[j] = name
                    }
                }
                continue
            }
            guard cells.indices.contains(subjectIndex), cells[subjectIndex].contains(where: { $0.isLetter }) else { continue }
            for (j,label) in labels where cells.indices.contains(j) && ["1","2","3","4","5","зач","н/а"].contains(cells[j].lowercased()) {
                results.append(TermResult(subject:cells[subjectIndex],period:label,value:cells[j]))
            }
        }
        return results
    }
}

struct GradeBoard: View {
    @EnvironmentObject var store: AppStore
    @State private var report = false
    @State private var query = ""
    var body: some View {
        let s = store.data.school
        let valid = s.gradeOwner == s.studentID
        let marks = valid ? (s.marks ?? []) : []
        let results = valid ? (s.results ?? []) : []
        let groups = Dictionary(grouping:marks,by:\.subject)
        let subjects = Set(groups.keys).union(results.map(\.subject)).union(store.effectiveLessons.map(\.subject))
        List {
            Section {
                Button("Обновить оценки",systemImage:"arrow.clockwise") { Task { await store.syncSchool(grades:true) } }.disabled(store.busy)
                Button("Итоги из отчёта СГО",systemImage:"doc.text.magnifyingglass") { report = true }
                    .disabled(!valid || s.studentID == nil)
            } footer: {
                Text("Среднее без весов по сохранённым оценкам. При первом обновлении загружаются последние 14 дней. Итоги берутся из отчёта школы.")
                if let d = s.gradeSync { Text("Обновлено " + d.formatted(date:.abbreviated,time:.shortened)) }
                else { Text(s.message) }
            }
            Section("Предметы") {
                if subjects.isEmpty { Text("Подключите дневник СГО в профиле.").foregroundStyle(.secondary) }
                ForEach(subjects.sorted().filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) },id:\.self) { name in
                    let points = groups[name] ?? []
                    let finals = results.filter { $0.subject == name }.sorted { $0.period < $1.period }
                    DisclosureGroup {
                        ForEach(finals) { item in LabeledContent(item.period,value:item.value).bold() }
                        ForEach(points.reversed()) { mark in LabeledContent(mark.date,value:String(mark.value)) }
                        if points.isEmpty && finals.isEmpty { Text("Оценок пока нет").foregroundStyle(.secondary) }
                    } label: {
                        VStack(alignment:.leading,spacing:9) {
                            HStack {
                                Text(name).font(.headline)
                                Spacer()
                                Text(GradeMath.mean(points)).font(.system(.title2,design:.rounded,weight:.bold)).monospacedDigit().contentTransition(.numericText())
                            }
                            HStack(spacing:5) {
                                ForEach(points.suffix(7)) { mark in
                                    Text(String(mark.value)).font(.subheadline.bold()).frame(width:26,height:29)
                                        .background((mark.value >= 4 ? Color.green : mark.value == 3 ? Color.orange : Color.red).opacity(0.17),in:RoundedRectangle(cornerRadius:7))
                                }
                            }
                            if !finals.isEmpty { Text(finals.map { $0.period + " · " + $0.value }.joined(separator:"   ")).font(.caption.bold()).foregroundStyle(store.data.preferences.accent) }
                        }.padding(.vertical,6)
                    }
                }
            }
        }.navigationTitle("Оценки").searchable(text:$query,prompt:"Предмет")
        .sheet(isPresented:$report) { SchoolReport(owner:s.studentID, year:s.yearID) }
    }
}

private struct SchoolReport: View {
    let owner:Int?
    let year:Int?
    @EnvironmentObject var store:AppStore
    @Environment(\.dismiss) var dismiss
    @State private var web = WKWebView()
    @State private var preview:[TermResult] = []
    @State private var hint = "Откройте отчёт с итоговыми отметками своего ученика и нажмите «Прочитать»."
    var body: some View {
        VStack(spacing:0) {
            Text(hint).font(.footnote).padding()
            if preview.isEmpty {
                ReportPage(web:web)
            } else {
                List(preview) { x in LabeledContent(x.subject + " · " + x.period,value:x.value) }
            }
        }
        .safeAreaInset(edge:.bottom) {
            HStack {
                Button("Закрыть") { dismiss() }
                Spacer()
                if preview.isEmpty { Button("Прочитать") { Task { await read() } } }
                else { Button("Сохранить") {
                    guard owner == store.data.school.studentID, year == store.data.school.yearID else { dismiss(); return }
                    var rows = store.data.school.results ?? []
                    rows.removeAll { row in preview.contains { $0.id == row.id } }
                    store.data.school.results = rows + preview
                    store.save(); dismiss()
                } }
            }.padding().background(.bar)
        }
    }
    @MainActor func read() async {
        let script = """
        (() => {
          if(location.origin !== "https://sgo.cit73.ru") return [];
          let docs=[document];
          for(let frame of document.querySelectorAll('iframe')){try{if(frame.contentDocument)docs.push(frame.contentDocument)}catch{}}
          return docs.flatMap(d=>Array.from(d.querySelectorAll("table")).filter(t=>t.offsetWidth).map(t=>Array.from(t.rows).slice(0,120).map(r=>Array.from(r.cells,c=>c.innerText.trim().slice(0,120)))));
        })()
        """
        guard let tables = try? await web.evaluateJavaScript(script) as? [[[String]]] else { hint = "Таблица не открылась. Вернитесь к отчёту СГО."; return }
        var unique = [String:TermResult]()
        for table in tables { for row in GradeMath.parse(table) { unique[row.id] = row } }
        preview = unique.values.sorted { $0.id < $1.id }
        hint = preview.isEmpty ? "Не нашёл таблицу с предметами и периодами. Откройте итоговый отчёт в виде таблицы." : "Проверьте ученика и отметки перед сохранением."
    }
}

private struct ReportPage:UIViewRepresentable {
    let web:WKWebView
    func makeUIView(context:Context) -> WKWebView {
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url:SGOService.base))
        return web
    }
    func updateUIView(_ uiView:WKWebView,context:Context) {}
}
