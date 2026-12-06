package com.hcmmedia.bucketlist

import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.view.LayoutInflater
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.TextView
import com.google.android.gms.ads.nativead.NativeAd
import com.google.android.gms.ads.nativead.NativeAdView
import io.flutter.plugins.googlemobileads.NativeAdFactory
import java.util.concurrent.atomic.AtomicReference

class NativeAdFactoryImpl(
    private val context: Context,
    private val factoryId: String
) : NativeAdFactory {
    private val nativeAd = AtomicReference<NativeAd?>()

    override fun createNativeAd(
        nativeAd: NativeAd,
        customOptions: MutableMap<String, Any>?
    ): NativeAdView {
        val layoutId = when (factoryId) {
            "listTile" -> context.resources.getIdentifier(
                "list_tile_native_ad", "layout", context.packageName
            )
            "mediumRectangle" -> context.resources.getIdentifier(
                "medium_rectangle_native_ad", "layout", context.packageName
            )
            else -> throw IllegalArgumentException("Unknown factory id: $factoryId")
        }

        val nativeAdView = LayoutInflater.from(context)
            .inflate(layoutId, null) as NativeAdView

        // Set the media view
        nativeAdView.mediaView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_media", "id", context.packageName)
        )

        // Set other ad assets
        nativeAdView.headlineView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_headline", "id", context.packageName)
        )
        nativeAdView.bodyView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_body", "id", context.packageName)
        )
        nativeAdView.callToActionView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_call_to_action", "id", context.packageName)
        )
        nativeAdView.iconView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_icon", "id", context.packageName)
        )
        nativeAdView.advertiserView = nativeAdView.findViewById(
            context.resources.getIdentifier("ad_advertiser", "id", context.packageName)
        )
        
        // Transfer the data from the native ad to the views
        (nativeAdView.headlineView as TextView).text = nativeAd.headline
        nativeAdView.mediaView?.mediaContent = nativeAd.mediaContent

        if (nativeAd.body != null) {
            (nativeAdView.bodyView as TextView).text = nativeAd.body
            nativeAdView.bodyView?.visibility = View.VISIBLE
        } else {
            nativeAdView.bodyView?.visibility = View.INVISIBLE
        }

        if (nativeAd.callToAction != null) {
            (nativeAdView.callToActionView as Button).text = nativeAd.callToAction
            nativeAdView.callToActionView?.visibility = View.VISIBLE
        } else {
            nativeAdView.callToActionView?.visibility = View.INVISIBLE
        }

        if (nativeAd.icon != null) {
            (nativeAdView.iconView as ImageView).setImageDrawable(nativeAd.icon?.drawable)
            nativeAdView.iconView?.visibility = View.VISIBLE
        } else {
            nativeAdView.iconView?.visibility = View.GONE
        }

        if (nativeAd.advertiser != null) {
            (nativeAdView.advertiserView as TextView).text = nativeAd.advertiser
            nativeAdView.advertiserView?.visibility = View.VISIBLE
        } else {
            nativeAdView.advertiserView?.visibility = View.INVISIBLE
        }

        applyTheme(nativeAdView, customOptions)

        // Associate the native ad with the native ad view
        nativeAdView.setNativeAd(nativeAd)

        return nativeAdView
    }

    // Colours come from the Flutter theme (ARGB ints); fallbacks match the old light look.
    private fun applyTheme(root: NativeAdView, options: Map<String, Any>?) {
        fun color(key: String, fallback: Int): Int =
            (options?.get(key) as? Number)?.toLong()?.toInt() ?: fallback

        val isDark = options?.get("isDark") as? Boolean ?: false
        val bg = color("background", if (isDark) Color.BLACK else Color.WHITE)
        val fg = color("onBackground", if (isDark) Color.WHITE else Color.BLACK)
        val accent = color("accent", Color.parseColor("#1A73E8"))
        val onAccent = color("onAccent", Color.WHITE)
        // Secondary text: onBackground at ~70% alpha keeps contrast on both themes.
        val secondary = (fg and 0x00FFFFFF) or (0xB3 shl 24)

        root.setBackgroundColor(bg)
        (root.headlineView as? TextView)?.setTextColor(fg)
        (root.bodyView as? TextView)?.setTextColor(secondary)
        (root.advertiserView as? TextView)?.setTextColor(secondary)
        (root.callToActionView as? Button)?.apply {
            backgroundTintList = ColorStateList.valueOf(accent)
            setTextColor(onAccent)
        }
        root.findViewById<TextView>(
            context.resources.getIdentifier("ad_attribution", "id", context.packageName)
        )?.apply {
            setBackgroundColor(accent)
            setTextColor(onAccent)
        }
    }
}
