package app.keyport.ide

import android.content.Context
import android.net.ConnectivityManager
import java.net.Inet4Address

/**
 * How the joining phone reaches the host's room. All connection types carry the exact same end-to-end
 * encrypted handshake (LinkCrypto): even the coming relay server only ever shuttles ciphertext it
 * cannot read, so adding it later does not change the trust model.
 *
 * WIFI: NSD/mDNS discovery on the local network.
 * USB: phone-to-phone over a USB cable via USB tethering - the tethered phone's gateway IS the editor
 * phone, so we connect straight to it. (adb forward from a PC also works: the host listens on loopback.)
 * REMOTE: reserved for the KeyPort server - "coming soon", intentionally unavailable until demonstrated.
 */
enum class LinkConnType { WIFI, USB, REMOTE }

object LinkConnectors {
    /** The editor phone's address on a USB-tethering link (the tether network's gateway), or null. */
    fun usbGateway(ctx: Context): String? {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager ?: return null
        for (n in cm.allNetworks) {
            val lp = cm.getLinkProperties(n) ?: continue
            val ifName = lp.interfaceName ?: continue
            if (!(ifName.startsWith("rndis") || ifName.startsWith("usb") || ifName.startsWith("ncm"))) continue
            for (r in lp.routes) {
                val g = r.gateway
                if (g is Inet4Address && !g.isAnyLocalAddress) return g.hostAddress
            }
        }
        return null
    }
}
