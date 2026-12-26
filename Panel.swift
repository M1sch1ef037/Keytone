import SwiftUI
import ServiceManagement

let mint = Color(red:0.38,green:0.91,blue:0.76)
let ink = Color(red:0.075,green:0.092,blue:0.118)
let tones: [Color] = [.init(white:0.36),.init(red:0.19,green:0.5,blue:1),.init(red:0.71,green:0.44,blue:0.25),.init(red:1,green:0.31,blue:0.35),.init(red:0.55,green:0.38,blue:0.95),.init(red:0.84,green:0.61,blue:1),.init(white:0.87),mint]

struct Keycap: View {
    let i:Int
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:6).fill(i == 6 ? Color(white:0.35) : tones[i].opacity(0.55)).frame(width:27,height:25).offset(y:1)
            RoundedRectangle(cornerRadius:5).fill(tones[i].gradient).overlay(RoundedRectangle(cornerRadius:5).strokeBorder(.white.opacity(0.24),lineWidth:1)).frame(width:23,height:19).offset(y:-2)
            Image(systemName:"plus").font(.system(size:12,weight:.heavy)).foregroundStyle(.black.opacity(0.58)).offset(y:-2)
        }.frame(width:29,height:29)
    }
}

struct SoundRow: View {
    let name:String, symbol:String
    @Binding var on:Bool
    @Binding var level:Double
    var play:()->Void
    var body: some View {
        HStack(spacing:8) {
            Button(action:play) {
                HStack(spacing:8) {
                    Image(systemName:symbol).font(.system(size:15)).frame(width:21).foregroundStyle(on ? mint : .gray)
                    Text(name).font(.system(size:13,weight:.medium))
                }.frame(width:116,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Послушать")
            Slider(value:$level,in:0...1,onEditingChanged:{ editing in if !editing && on { play() } })
                .accessibilityLabel(name).controlSize(.small).disabled(!on)
            Text("\(Int((level*100).rounded()))%").font(.system(size:11).monospacedDigit()).foregroundStyle(.secondary).frame(width:34,alignment:.trailing)
            Toggle(name,isOn:$on).toggleStyle(.switch).labelsHidden().controlSize(.small)
        }.frame(height:32)
    }
}

struct Panel: View {
    @ObservedObject var model:Model
    @State private var hovered = -1
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var loginHint = ""
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:12) {
                Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:46,height:46)
                VStack(alignment:.leading,spacing:4) {
                    Text("Keytone").font(.system(size:20,weight:.bold,design:.rounded))
                    HStack(spacing:5) {
                        Circle().fill(!model.fault.isEmpty ? Color.red : !model.prefs.enabled ? .gray : model.connected && model.reason.isEmpty ? mint : .orange).frame(width:6,height:6)
                        Text(model.status).font(.system(size:11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                Spacer()
                Toggle("Включить звук",isOn:$model.prefs.enabled).toggleStyle(.switch).labelsHidden()
                    .onChange(of:model.prefs.enabled) { _,_ in model.update() }
            }.padding(.bottom,14)
            if !model.connected && model.prefs.enabled {
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:3) {
                        Text("Мониторинг ввода").font(.system(size:12,weight:.semibold))
                        Text(model.asked ? "Включи Keytone и открой заново, если попросит macOS." : "Для звука в других приложениях. Текст не сохраняется.").font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    Spacer(minLength:0)
                    Button { model.authorize() } label: {
                        Text(model.asked ? "Настройки" : "Разрешить").font(.system(size:12,weight:.semibold))
                            .foregroundStyle(ink).padding(.horizontal,12).padding(.vertical,7)
                            .background(mint,in:Capsule())
                    }.buttonStyle(.plain)
                }.padding(12).background(mint.opacity(0.09),in:RoundedRectangle(cornerRadius:13)).padding(.bottom,14)
            }
            if model.page { settings } else { sounds }
            Divider().padding(.top,14)
            HStack {
                Button { model.page.toggle() } label:{
                    Label(model.page ? "К звукам" : "Настройки", systemImage:model.page ? "chevron.left" : "gearshape")
                }
                Spacer()
                Button("Выйти") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }.font(.system(size:12,weight:.medium)).buttonStyle(.plain).foregroundStyle(.secondary).padding(.top,13)
        }.padding(18).frame(width:396)
            .background(LinearGradient(colors:[Color(red:0.125,green:0.15,blue:0.18),ink],startPoint:.topLeading,endPoint:.bottomTrailing))
            .tint(mint).environment(\.colorScheme,.dark)
    }
    var sounds:some View {
        VStack(spacing:10) {
            HStack {
                Text("Переключатели").font(.system(size:14,weight:.semibold))
                Spacer()
                Image(systemName:"speaker.wave.2").font(.caption)
                Text("Нажми для пробы").font(.caption)
            }.foregroundStyle(.secondary)
            VStack(spacing:7) {
                ForEach(0..<4,id:\.self) { row in
                    HStack(spacing:8) {
                        ForEach(0..<2,id:\.self) { col in
                            let i = row*2+col
                            let picked = i == model.prefs.pack
                            Button { model.preview(i) } label:{
                                HStack(spacing:8) {
                                    Keycap(i:i)
                                    Text(titles[i]).font(.system(size:12,weight:.medium)).lineLimit(1).minimumScaleFactor(0.88)
                                    Spacer(minLength:0)
                                    if picked { Image(systemName:"checkmark").font(.system(size:10,weight:.bold)).foregroundStyle(mint) }
                                }.padding(.horizontal,9).frame(maxWidth:.infinity).frame(height:44)
                                    .background(picked ? mint.opacity(0.12) : .white.opacity(hovered == i ? 0.12 : 0.055),in:RoundedRectangle(cornerRadius:11))
                                    .overlay(RoundedRectangle(cornerRadius:11).strokeBorder(picked ? mint.opacity(0.72) : .white.opacity(0.065),lineWidth:1))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).onHover { inside in hovered = inside ? i : -1 }
                            .accessibilityAddTraits(picked ? .isSelected : [])
                        }
                    }
                }
            }
            Divider().padding(.top,4)
            VStack(spacing:1) {
                SoundRow(name:"Клавиатура",symbol:"keyboard",on:$model.prefs.keys,level:$model.prefs.keyLevel) { model.preview(model.prefs.pack) }
                SoundRow(name:"Клики",symbol:"computermouse",on:$model.prefs.clicks,level:$model.prefs.clickLevel) {
                    if canPlay {
                        model.mouse(0)
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.09) { if canPlay { model.mouse(1) } }
                    }
                }
                SoundRow(name:"Прокрутка",symbol:"arrow.up.arrow.down",on:$model.prefs.wheel,level:$model.prefs.wheelLevel) { if canPlay { model.mouse(2) } }
            }
        }
    }
    var canPlay:Bool { model.prefs.enabled && model.reason.isEmpty }
    func option(_ title:String,_ flag:Binding<Bool>) -> some View {
        Toggle(isOn:flag) { Text(title).frame(maxWidth:.infinity,alignment:.leading) }.toggleStyle(.switch).controlSize(.small).font(.system(size:13)).frame(height:25)
    }
    var settings: some View {
        VStack(alignment:.leading,spacing:7) {
            option("Стерео по положению клавиш",$model.prefs.stereo)
            option("Звук отпускания клавиш",$model.prefs.release)
            option("Выровнять звук тапа",Binding(
                get:{ model.prefs.normalizeTap ?? true },
                set:{ model.prefs.normalizeTap = $0 }))
                .help("Короткий тап звучит как обычное нажатие. Меняется только звук.")
            option("Запуск при входе в macOS",$login).onChange(of:login) { _,enabled in
                let service = SMAppService.mainApp
                do {
                    if enabled && service.status != .enabled { try service.register() }
                    if !enabled && service.status == .enabled { try service.unregister() }
                    if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
                    loginHint = ""
                } catch { loginHint = "Проверь раздел «Объекты входа» в macOS." }
                login = service.status == .enabled
            }
            if !loginHint.isEmpty { Text(loginHint).font(.caption).foregroundStyle(.orange) }
            Divider().padding(.vertical,4)
            Text("Автопауза").font(.system(size:14,weight:.semibold)).foregroundStyle(.secondary)
            option("Когда используется микрофон",$model.prefs.mic)
            option("При звуке в другом приложении",$model.prefs.music)
            option("В полноэкранных приложениях",$model.prefs.fullscreen)
            option("При дублировании экрана",$model.prefs.mirror)
            Divider().padding(.vertical,4)
            Text("Правый клик по значку в строке меню включает и выключает звук.").fixedSize(horizontal:false,vertical:true).font(.caption).foregroundStyle(.secondary)
            Button("Источники звуков и лицензии") {
                if let url = Bundle.main.url(forResource:"Credits",withExtension:"txt") { NSWorkspace.shared.open(url) }
            }.buttonStyle(.plain).font(.caption).foregroundStyle(mint)
        }
    }
}
