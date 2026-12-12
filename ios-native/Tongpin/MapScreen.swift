import SwiftUI
import MapKit

struct MapScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var showSos = false

    var body: some View {
        let st = model.state
        let me = st?.myLocation
        let you = st?.partner?.location
        let hasPartner = st?.partner != nil
        let distance: Double? = {
            guard let me = me, let you = you else { return nil }
            return Geo.meters(me.lat, me.lng, you.lat, you.lng)
        }()

        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 0) {
                    Text("同").foregroundColor(.coral)
                    Text("频").foregroundColor(.ink)
                }
                .font(.system(size: 20, weight: .heavy))

                Spacer()

                if let p = st?.partner {
                    Text("\(p.name)\(p.online ? " · 在线" : "")")
                        .font(.system(size: 12))
                        .foregroundColor(p.online && p.sharing ? Color(red: 0.117, green: 0.498, blue: 0.31) : .muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(p.online && p.sharing
                                           ? Color(red: 0.917, green: 0.969, blue: 0.941)
                                           : Color.white)
                        )
                        .overlay(Capsule().stroke(Color.lineC, lineWidth: 1))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text(hasPartner ? "我们之间" : "当前")
                    .font(.system(size: 12))
                    .foregroundColor(.muted)
                Text(distance.map { Geo.distanceText($0) } ?? (hasPartner ? "等待对方定位" : "未定位"))
                    .font(.system(size: 38, weight: .heavy))
                    .foregroundColor(.ink)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundColor(.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 6)

            TongpinMapView(
                me: me,
                partner: you,
                partnerName: st?.partner?.name ?? "",
                partnerColor: st?.partner?.color ?? "#2F80ED",
                myColor: st?.me.color ?? "#F26B5B",
                myTrack: st?.myTrack ?? [],
                partnerTrack: st?.partnerTrack ?? [],
                places: st?.places ?? [],
                regionKey: regionKey
            )
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.lineC, lineWidth: 1)
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 12)

            HStack(spacing: 0) {
                stepColumn(title: "我今天", a: model.state?.activity?.me)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Rectangle()
                    .fill(Color.lineC)
                    .frame(width: 1, height: 34)
                stepColumn(title: "\(st?.partner?.name ?? "TA") 今天", a: model.state?.activity?.partner)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 14)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
            .padding(.horizontal, 20)
            .padding(.bottom, 10)

            HStack(spacing: 10) {
                Button {
                    Task { await model.toggleSharing() }
                } label: {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(st?.me.sharing == true
                                  ? Color(red: 0.153, green: 0.682, blue: 0.376)
                                  : Color(red: 0.788, green: 0.757, blue: 0.706))
                            .frame(width: 7, height: 7)
                        Text(st?.me.sharing == true ? "正在共享" : "已暂停共享")
                            .font(.system(size: 14, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.lineC, lineWidth: 1))
                .foregroundColor(.ink)

                Button {
                    showSos = true
                } label: {
                    Text("紧急求助")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(red: 1, green: 0.929, blue: 0.914)))
                .foregroundColor(.coral)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
        .background(Color.paper.ignoresSafeArea())
        .alert("发出紧急求助？", isPresented: $showSos) {
            Button("取消", role: .cancel) {}
            Button("发出", role: .destructive) {
                Task { await model.sos() }
            }
        } message: {
            Text("对方会立刻收到提醒，并看到你此刻的位置。")
        }
    }

    private func stepLabel(_ a: ActivityInfo?) -> String {
        guard let a = a else { return "还没数据" }
        if a.walking { return "步 · 正在走路" }
        if a.steps <= 0 { return "步 · 还没动" }
        if a.walkSec >= 60 {
            let m = a.walkSec / 60
            return m < 60 ? "步 · 走了 \(m) 分钟" : "步 · 走了 \(m / 60) 小时 \(m % 60) 分"
        }
        return "步 · 刚出门"
    }

    private func stepColumn(title: String, a: ActivityInfo?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5)).foregroundColor(.muted)
            Text(a == nil ? "—" : "\(a!.steps)")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.ink)
            Text(stepLabel(a)).font(.system(size: 10.5)).foregroundColor(.muted)
        }
    }

    private var subtitle: String {
        guard let st = model.state else { return "连接中…" }
        guard let p = st.partner else { return "还没有配对的人，去「我的」用配对码连起来" }
        guard p.sharing else { return "\(p.name) 关掉了位置共享" }
        guard let loc = p.location else { return "对方还没上报位置" }
        var s = p.name
        if let b = loc.battery { s += " · 电量 \(b)%" }
        if let ts = loc.ts { s += " · \(ts.relative)" }
        return s
    }

    private var regionKey: String {
        guard let st = model.state else { return "" }
        let a = st.myLocation.map { "\(String(format: "%.3f", $0.lat)),\(String(format: "%.3f", $0.lng))" } ?? ""
        let b = st.partner?.location.map { "\(String(format: "%.3f", $0.lat)),\(String(format: "%.3f", $0.lng))" } ?? ""
        return a + "|" + b + "|\(st.places.count)"
    }
}

// MARK: - 地图封装

final class TongpinPin: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let color: UIColor

    init(coordinate: CLLocationCoordinate2D, title: String, color: UIColor) {
        self.coordinate = coordinate
        self.title = title
        self.color = color
    }
}

struct TongpinMapView: UIViewRepresentable {
    var me: GeoLocation?
    var partner: GeoLocation?
    var partnerName: String
    var partnerColor: String
    var myColor: String
    var myTrack: [TrackPoint]
    var partnerTrack: [TrackPoint]
    var places: [Place]
    var regionKey: String

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsCompass = true
        map.showsScale = true
        map.pointOfInterestFilter = .excludingAll
        map.overrideUserInterfaceStyle = .light
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)

        var coords: [CLLocationCoordinate2D] = []

        if let me = me {
            let c = CLLocationCoordinate2D(latitude: me.lat, longitude: me.lng)
            coords.append(c)
            map.addAnnotation(TongpinPin(coordinate: c, title: "我", color: UIColor(Color(hex: myColor))))
        }
        if let p = partner {
            let c = CLLocationCoordinate2D(latitude: p.lat, longitude: p.lng)
            coords.append(c)
            map.addAnnotation(TongpinPin(coordinate: c, title: partnerName, color: UIColor(Color(hex: partnerColor))))
        }

        if partnerTrack.count > 1 {
            let pts = partnerTrack.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
            let line = MKPolyline(coordinates: pts, count: pts.count)
            line.title = "partnerTrack"
            map.addOverlay(line)
        }
        if myTrack.count > 1 {
            let pts = myTrack.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lng) }
            let line = MKPolyline(coordinates: pts, count: pts.count)
            line.title = "myTrack"
            map.addOverlay(line)
        }

        for p in places {
            let circle = MKCircle(center: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lng), radius: Double(p.radius))
            circle.title = "place"
            map.addOverlay(circle)
        }

        if context.coordinator.lastKey != regionKey, !coords.isEmpty {
            context.coordinator.lastKey = regionKey
            let rects = coords.map { MKMapRect(origin: MKMapPoint($0), size: MKMapSize(width: 0, height: 0)) }
            let union = rects.dropFirst().reduce(rects[0]) { $0.union($1) }
            if coords.count > 1 {
                map.setVisibleMapRect(union, edgePadding: UIEdgeInsets(top: 60, left: 50, bottom: 60, right: 50), animated: true)
            } else if let first = coords.first {
                map.setRegion(MKCoordinateRegion(center: first, latitudinalMeters: 1200, longitudinalMeters: 1200), animated: true)
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastKey = ""

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let pin = annotation as? TongpinPin else { return nil }
            let id = "tongpin"
            let view = (mapView.dequeueReusableAnnotationView(withIdentifier: id) as? MKMarkerAnnotationView)
                ?? MKMarkerAnnotationView(annotation: pin, reuseIdentifier: id)
            view.annotation = pin
            view.markerTintColor = pin.color
            view.glyphTintColor = .white
            view.glyphText = String(pin.title?.prefix(1) ?? "·")
            view.canShowCallout = true
            view.displayPriority = .required
            return view
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            if let line = overlay as? MKPolyline {
                let r = MKPolylineRenderer(polyline: line)
                r.strokeColor = line.title == "partnerTrack"
                    ? UIColor(red: 0.184, green: 0.502, blue: 0.929, alpha: 0.55)
                    : UIColor(red: 0.949, green: 0.420, blue: 0.357, alpha: 0.55)
                r.lineWidth = 4
                r.lineCap = .round
                return r
            }
            if let circle = overlay as? MKCircle {
                let r = MKCircleRenderer(circle: circle)
                r.strokeColor = UIColor(red: 0.949, green: 0.420, blue: 0.357, alpha: 0.7)
                r.fillColor = UIColor(red: 0.949, green: 0.420, blue: 0.357, alpha: 0.08)
                r.lineWidth = 1.5
                return r
            }
            return MKOverlayRenderer(overlay: overlay)
        }
    }
}
