package com.example.btmouse

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.*
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import java.util.concurrent.Executors
import kotlin.math.abs

@SuppressLint("MissingPermission")
class MainActivity : Activity() {

    private var hid: BluetoothHidDevice? = null
    private var host: BluetoothDevice? = null
    private lateinit var status: TextView

    private val DESC = byteArrayOf(
        0x05, 0x01, 0x09, 0x02, 0xA1.toByte(), 0x01, 0x09, 0x01, 0xA1.toByte(), 0x00,
        0x05, 0x09, 0x19, 0x01, 0x29, 0x03, 0x15, 0x00, 0x25, 0x01, 0x95.toByte(), 0x03, 0x75, 0x01, 0x81.toByte(), 0x02,
        0x95.toByte(), 0x01, 0x75, 0x05, 0x81.toByte(), 0x03,
        0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x09, 0x38, 0x15, 0x81.toByte(), 0x25, 0x7F,
        0x75, 0x08, 0x95.toByte(), 0x03, 0x81.toByte(), 0x06,
        0xC0.toByte(), 0xC0.toByte()
    )

    private val callback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, registered: Boolean) {
            ui(if (registered) "جاهز. اضغط (اختيار جهاز) للاتصال" else "غير مسجل")
        }
        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> { host = device; ui("متصل بـ ${device.name}") }
                BluetoothProfile.STATE_DISCONNECTED -> { host = null; ui("انقطع الاتصال") }
            }
        }
    }

    private val listener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (profile != BluetoothProfile.HID_DEVICE) return
            val h = proxy as BluetoothHidDevice
            hid = h
            val sdp = BluetoothHidDeviceAppSdpSettings(
                "BT Mouse", "Phone as mouse", "BTMouse",
                BluetoothHidDevice.SUBCLASS1_MOUSE, DESC
            )
            h.registerApp(sdp, null, null, Executors.newSingleThreadExecutor(), callback)
        }
        override fun onServiceDisconnected(profile: Int) { hid = null; host = null }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        buildUi()
        if (Build.VERSION.SDK_INT >= 31) {
            requestPermissions(arrayOf(
                Manifest.permission.BLUETOOTH_CONNECT,
                Manifest.permission.BLUETOOTH_ADVERTISE), 1)
        } else startHid()
    }

    override fun onRequestPermissionsResult(c: Int, p: Array<out String>, r: IntArray) {
        if (r.isNotEmpty() && r.all { it == 0 }) startHid() else ui("الصلاحيات مرفوضة")
    }

    private fun startHid() {
        val adapter = BluetoothAdapter.getDefaultAdapter()
        if (adapter == null || !adapter.isEnabled) { ui("فعّل البلوتوث أولاً"); return }
        adapter.getProfileProxy(this, listener, BluetoothProfile.HID_DEVICE)
    }

    private fun ui(t: String) = runOnUiThread { status.text = t }

    private fun report(b: Int, x: Int, y: Int, w: Int) {
        val h = hid ?: return
        val d = host ?: return
        h.sendReport(d, 0, byteArrayOf(b.toByte(), x.toByte(), y.toByte(), w.toByte()))
    }

    private fun move(dx: Int, dy: Int) {
        var x = dx; var y = dy
        while (x != 0 || y != 0) {
            val sx = x.coerceIn(-127, 127); val sy = y.coerceIn(-127, 127)
            report(0, sx, sy, 0); x -= sx; y -= sy
        }
    }

    private fun click(mask: Int) { report(mask, 0, 0, 0); report(0, 0, 0, 0) }

    private fun buildUi() {
        val root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(24, 48, 24, 24) }
        status = TextView(this).apply { text = "جاري التهيئة..."; textSize = 16f; gravity = Gravity.CENTER }
        val row = LinearLayout(this)
        val b1 = Button(this).apply { text = "إظهار للاقتران"; setOnClickListener { makeDiscoverable() } }
        val b2 = Button(this).apply { text = "اختيار جهاز"; setOnClickListener { pickDevice() } }
        row.addView(b1, LinearLayout.LayoutParams(0, -2, 1f))
        row.addView(b2, LinearLayout.LayoutParams(0, -2, 1f))

        val pad = View(this).apply { setBackgroundColor(Color.parseColor("#E0E0E0")) }
        setupTouch(pad)

        val clicks = LinearLayout(this)
        val l = Button(this).apply { text = "يسار"; setOnClickListener { click(1) } }
        val m = Button(this).apply { text = "وسط"; setOnClickListener { click(4) } }
        val r = Button(this).apply { text = "يمين"; setOnClickListener { click(2) } }
        listOf(l, m, r).forEach { clicks.addView(it, LinearLayout.LayoutParams(0, 160, 1f)) }

        root.addView(status, LinearLayout.LayoutParams(-1, -2))
        root.addView(row, LinearLayout.LayoutParams(-1, -2))
        root.addView(pad, LinearLayout.LayoutParams(-1, 0, 1f).apply { setMargins(0, 24, 0, 24) })
        root.addView(clicks, LinearLayout.LayoutParams(-1, -2))
        setContentView(root)
    }

    private fun makeDiscoverable() {
        startActivity(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
            .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120))
    }

    private fun pickDevice() {
        val devices = BluetoothAdapter.getDefaultAdapter().bondedDevices.toList()
        if (devices.isEmpty()) { ui("اقرن الهاتف الآخر أولاً من إعدادات البلوتوث"); return }
        AlertDialog.Builder(this).setTitle("اختر الجهاز المراد التحكم به")
            .setItems(devices.map { it.name ?: it.address }.toTypedArray()) { _, i ->
                hid?.connect(devices[i]); ui("جاري الاتصال...")
            }.show()
    }

    private fun setupTouch(v: View) {
        var lx = 0f; var ly = 0f; var sy = 0f
        var downT = 0L; var moved = false; var maxP = 1; var scrollAcc = 0f
        val sens = 1.8f
        v.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> { lx = e.x; ly = e.y; downT = e.eventTime; moved = false; maxP = 1; scrollAcc = 0f }
                MotionEvent.ACTION_POINTER_DOWN -> { maxP = 2; sy = (e.getY(0) + e.getY(1)) / 2 }
                MotionEvent.ACTION_MOVE -> {
                    if (e.pointerCount == 1 && maxP == 1) {
                        val dx = e.x - lx; val dy = e.y - ly
                        if (abs(dx) + abs(dy) > 8) moved = true
                        move((dx * sens).toInt(), (dy * sens).toInt())
                        lx = e.x; ly = e.y
                    } else if (e.pointerCount >= 2) {
                        val cy = (e.getY(0) + e.getY(1)) / 2
                        scrollAcc += cy - sy; sy = cy
                        if (abs(scrollAcc) > 6) moved = true
                        val steps = (scrollAcc / 25).toInt()
                        if (steps != 0) { report(0, 0, 0, -steps); scrollAcc -= steps * 25 }
                    }
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved && e.eventTime - downT < 250) click(if (maxP >= 2) 2 else 1)
                }
            }
            true
        }
    }

    override fun onDestroy() {
        hid?.unregisterApp()
        BluetoothAdapter.getDefaultAdapter()?.closeProfileProxy(BluetoothProfile.HID_DEVICE, hid)
        super.onDestroy()
    }
}
