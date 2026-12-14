import UIKit
import WebKit
import Capacitor

// Pantalla principal de la app en iPhone. Agrega lo mismo que la versión de Android:
// barra de carga, aviso sin internet, deslizar para recargar, gesto para volver atrás,
// enlaces de WhatsApp / mapas ("intent://") y archivos descargables abiertos fuera de la app.
class MainViewController: CAPBridgeViewController {
    static let azulRemax = UIColor(red: 0, green: 61 / 255, blue: 165 / 255, alpha: 1)

    private let barraCarga = UIProgressView(progressViewStyle: .bar)
    private let avisoSinConexion = UIView()
    private let recargar = UIRefreshControl()
    private var observadorProgreso: NSKeyValueObservation?
    private var delegadoNavegacion: DelegadoNavegacion?

    // El mapa de remax.pe pide los mosaicos de OpenStreetMap por http://; los pasamos a https://
    // para que el iPhone no los bloquee y el mapa no quede en gris.
    private static let jsMapaHttps = """
    (function(){
      function arreglar(n){
        if(n && n.tagName==='IMG' && n.src && n.src.indexOf('http://')===0 && n.src.indexOf('tile.openstreetmap.org')>0){
          n.src='https://'+n.src.substring(7);
        }
      }
      new MutationObserver(function(ms){ms.forEach(function(m){
        if(m.type==='attributes'){arreglar(m.target);}
        m.addedNodes&&m.addedNodes.forEach(function(n){arreglar(n);
          if(n.querySelectorAll){n.querySelectorAll('img').forEach(arreglar);}});
      });}).observe(document.documentElement,{childList:true,subtree:true,attributes:true,attributeFilter:['src']});
    })();
    """

    override func capacitorDidLoad() {
        super.capacitorDidLoad()
        guard let webView = webView else { return }

        webView.configuration.userContentController.addUserScript(
            WKUserScript(source: Self.jsMapaHttps, injectionTime: .atDocumentStart, forMainFrameOnly: false))

        // Deslizar desde el borde izquierdo vuelve a la página anterior, como en Safari.
        webView.allowsBackForwardNavigationGestures = true

        // Reenviamos todo a Capacitor y agregamos lo nuestro encima.
        if let original = webView.navigationDelegate as? WebViewDelegationHandler {
            let delegado = DelegadoNavegacion(original: original, pantalla: self)
            delegadoNavegacion = delegado
            webView.navigationDelegate = delegado
        }

        crearDeslizarParaRecargar(webView)
        crearBarraCarga(webView)
        crearAvisoSinConexion(webView)
    }

    // MARK: - Deslizar para recargar

    private func crearDeslizarParaRecargar(_ webView: WKWebView) {
        webView.scrollView.bounces = true
        recargar.tintColor = Self.azulRemax
        recargar.addTarget(self, action: #selector(recargarPagina), for: .valueChanged)
        webView.scrollView.refreshControl = recargar
    }

    @objc private func recargarPagina() {
        mostrarAvisoSinConexion(false)
        if webView?.url == nil {
            loadWebView()
        } else {
            webView?.reload()
        }
    }

    func terminoCarga() {
        recargar.endRefreshing()
    }

    // MARK: - Barra de carga

    private func crearBarraCarga(_ webView: WKWebView) {
        barraCarga.progressTintColor = Self.azulRemax
        barraCarga.trackTintColor = .clear
        barraCarga.isHidden = true
        barraCarga.translatesAutoresizingMaskIntoConstraints = false
        webView.addSubview(barraCarga)
        NSLayoutConstraint.activate([
            barraCarga.leadingAnchor.constraint(equalTo: webView.leadingAnchor),
            barraCarga.trailingAnchor.constraint(equalTo: webView.trailingAnchor),
            barraCarga.topAnchor.constraint(equalTo: webView.safeAreaLayoutGuide.topAnchor),
            barraCarga.heightAnchor.constraint(equalToConstant: 3)
        ])
        observadorProgreso = webView.observe(\.estimatedProgress, options: [.new]) { [weak self] vista, _ in
            DispatchQueue.main.async {
                guard let self = self else { return }
                let progreso = Float(vista.estimatedProgress)
                if progreso >= 1 || !vista.isLoading {
                    self.barraCarga.isHidden = true
                    self.barraCarga.setProgress(0, animated: false)
                } else {
                    self.barraCarga.isHidden = false
                    self.barraCarga.setProgress(progreso, animated: true)
                    webViewSubir(self.barraCarga)
                }
            }
        }
    }

    // MARK: - Aviso sin conexión

    private func crearAvisoSinConexion(_ webView: WKWebView) {
        avisoSinConexion.backgroundColor = UIColor(red: 244 / 255, green: 246 / 255, blue: 251 / 255, alpha: 1)
        avisoSinConexion.isHidden = true
        avisoSinConexion.translatesAutoresizingMaskIntoConstraints = false

        let titulo = UILabel()
        titulo.text = "Sin conexión a internet"
        titulo.font = .systemFont(ofSize: 22, weight: .semibold)
        titulo.textColor = Self.azulRemax
        titulo.textAlignment = .center
        titulo.numberOfLines = 0

        let detalle = UILabel()
        detalle.text = "Revisa tu wifi o tus datos móviles e inténtalo de nuevo."
        detalle.font = .systemFont(ofSize: 16)
        detalle.textColor = UIColor(red: 90 / 255, green: 100 / 255, blue: 117 / 255, alpha: 1)
        detalle.textAlignment = .center
        detalle.numberOfLines = 0

        let reintentar = UIButton(type: .system)
        reintentar.setTitle("Reintentar", for: .normal)
        reintentar.setTitleColor(.white, for: .normal)
        reintentar.titleLabel?.font = .systemFont(ofSize: 17, weight: .semibold)
        reintentar.backgroundColor = Self.azulRemax
        reintentar.layer.cornerRadius = 8
        reintentar.contentEdgeInsets = UIEdgeInsets(top: 12, left: 32, bottom: 12, right: 32)
        reintentar.addTarget(self, action: #selector(recargarPagina), for: .touchUpInside)

        let pila = UIStackView(arrangedSubviews: [titulo, detalle, reintentar])
        pila.axis = .vertical
        pila.alignment = .center
        pila.spacing = 16
        pila.translatesAutoresizingMaskIntoConstraints = false
        avisoSinConexion.addSubview(pila)

        webView.addSubview(avisoSinConexion)
        NSLayoutConstraint.activate([
            avisoSinConexion.leadingAnchor.constraint(equalTo: webView.leadingAnchor),
            avisoSinConexion.trailingAnchor.constraint(equalTo: webView.trailingAnchor),
            avisoSinConexion.topAnchor.constraint(equalTo: webView.topAnchor),
            avisoSinConexion.bottomAnchor.constraint(equalTo: webView.bottomAnchor),
            pila.centerYAnchor.constraint(equalTo: avisoSinConexion.centerYAnchor),
            pila.leadingAnchor.constraint(equalTo: avisoSinConexion.leadingAnchor, constant: 32),
            pila.trailingAnchor.constraint(equalTo: avisoSinConexion.trailingAnchor, constant: -32)
        ])
    }

    func mostrarAvisoSinConexion(_ mostrar: Bool) {
        avisoSinConexion.isHidden = !mostrar
        if mostrar {
            barraCarga.isHidden = true
            webViewSubir(avisoSinConexion)
        }
    }

    // MARK: - Abrir fuera de la app

    func abrirFuera(_ url: URL, respaldo: URL? = nil) {
        UIApplication.shared.open(url, options: [:]) { abierto in
            if !abierto, let respaldo = respaldo {
                UIApplication.shared.open(respaldo, options: [:], completionHandler: nil)
            }
        }
    }
}

// Mantiene las vistas propias por encima del contenido de la página.
private func webViewSubir(_ vista: UIView) {
    vista.superview?.bringSubviewToFront(vista)
}

// Convierte un enlace "intent://" de Android en el enlace equivalente de iPhone.
// Ejemplo: intent://send?phone=51...#Intent;scheme=whatsapp;package=com.whatsapp;end
//          -> whatsapp://send?phone=51...
func convertirEnlaceIntent(_ url: URL) -> (directo: URL?, respaldo: URL?) {
    let texto = url.absoluteString
    guard let marca = texto.range(of: "#Intent;") else { return (nil, nil) }
    let resto = String(texto[texto.index(texto.startIndex, offsetBy: "intent://".count)..<marca.lowerBound])
    var esquema: String?
    var respaldo: URL?
    for parte in texto[marca.upperBound...].split(separator: ";") {
        if parte.hasPrefix("scheme=") {
            esquema = String(parte.dropFirst("scheme=".count))
        } else if parte.hasPrefix("S.browser_fallback_url=") {
            let valor = String(parte.dropFirst("S.browser_fallback_url=".count)).removingPercentEncoding ?? ""
            if valor.hasPrefix("https://") || valor.hasPrefix("http://") {
                respaldo = URL(string: valor)
            }
        }
    }
    var directo: URL?
    if let esquema = esquema {
        directo = URL(string: "\(esquema)://\(resto)")
        // WhatsApp en iPhone también acepta su enlace web, que sirve aunque no esté instalado.
        if respaldo == nil, esquema == "whatsapp" {
            respaldo = URL(string: "https://api.whatsapp.com/\(resto)")
        }
    }
    return (directo, respaldo)
}

// Recibe los avisos de navegación de la página, hace lo nuestro y los pasa a Capacitor.
class DelegadoNavegacion: NSObject, WKNavigationDelegate {
    let original: WebViewDelegationHandler
    weak var pantalla: MainViewController?
    private var fallo = false

    init(original: WebViewDelegationHandler, pantalla: MainViewController) {
        self.original = original
        self.pantalla = pantalla
        super.init()
    }

    // Lo que no manejamos aquí lo atiende Capacitor directamente.
    override func responds(to aSelector: Selector!) -> Bool {
        return super.responds(to: aSelector) || original.responds(to: aSelector)
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        return original.responds(to: aSelector) ? original : nil
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = navigationAction.request.url, url.scheme?.lowercased() == "intent" {
            let enlace = convertirEnlaceIntent(url)
            if let directo = enlace.directo {
                pantalla?.abrirFuera(directo, respaldo: enlace.respaldo)
            } else if let respaldo = enlace.respaldo {
                pantalla?.abrirFuera(respaldo)
            }
            decisionHandler(.cancel)
            return
        }
        original.webView(webView, decidePolicyFor: navigationAction, decisionHandler: decisionHandler)
    }

    // Los archivos que el iPhone no puede mostrar (por ejemplo, descargas) se abren en Safari.
    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        var esDescarga = !navigationResponse.canShowMIMEType
        if let http = navigationResponse.response as? HTTPURLResponse,
           let disposicion = http.value(forHTTPHeaderField: "Content-Disposition"),
           disposicion.lowercased().hasPrefix("attachment") {
            esDescarga = true
        }
        if esDescarga, navigationResponse.isForMainFrame, let url = navigationResponse.response.url,
           url.scheme == "https" || url.scheme == "http" {
            pantalla?.abrirFuera(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        fallo = false
        pantalla?.mostrarAvisoSinConexion(false)
        original.webView(webView, didStartProvisionalNavigation: navigation)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        original.webView(webView, didFinish: navigation)
        pantalla?.terminoCarga()
        pantalla?.mostrarAvisoSinConexion(fallo)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        original.webView(webView, didFail: navigation, withError: error)
        manejarError(error)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        original.webView(webView, didFailProvisionalNavigation: navigation, withError: error)
        manejarError(error)
    }

    private func manejarError(_ error: Error) {
        pantalla?.terminoCarga()
        let nsError = error as NSError
        // Cancelaciones normales (otro enlace tocado, descarga abierta afuera) no son falta de internet.
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        let sinInternet: Set<Int> = [
            NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorTimedOut,
            NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorDNSLookupFailed,
            NSURLErrorInternationalRoamingOff, NSURLErrorDataNotAllowed
        ]
        if nsError.domain == NSURLErrorDomain && sinInternet.contains(nsError.code) {
            fallo = true
            pantalla?.mostrarAvisoSinConexion(true)
        }
    }
}
