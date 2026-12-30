import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'transfer_mamash_page.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  final MobileScannerController _controller = MobileScannerController();
  bool _torchOn = false;
  String? _lastScanned;

  static const Color _bgDark = Color(0xFF121212);
  static const Color _accentGreen = Color(0xFF1DBF8A);

  bool _opened = false;

  // A Mamash QR holds "Mamash Pay ... Account number: 1234567890". Older codes held only the number.
  String? _mamashAccount(String v) {
    final m = RegExp(r'Mamash Pay[\s\S]*?Account number:\s*(\d{8,12})').firstMatch(v);
    if (m != null) return m.group(1);
    final bare = v.trim();
    return RegExp(r'^\d{8,12}$').hasMatch(bare) ? bare : null;
  }

  void _onDetect(BarcodeCapture capture) {
    if (_opened) return;
    final barcode = capture.barcodes.firstOrNull;
    final value = barcode?.rawValue;
    final account = value == null ? null : _mamashAccount(value);
    if (account != null) {
      _opened = true;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => TransferMamashPage(initialAccount: account)),
      );
      return;
    }
    if (value != null && value != _lastScanned) {
      setState(() => _lastScanned = value);
      _showScanResult(value);
    }
  }

  void _showScanResult(String value) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E1E1E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Scan result', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF262626),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(value, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() => _lastScanned = null);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _accentGreen,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                  ),
                  child: const Text('Continue', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgDark,
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: _onDetect,
          ),
          _buildOverlay(),
          _buildHeader(context),
          _buildBottomBar(),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back, color: Colors.white),
            ),
            const Text(
              'Scan QR Code',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
            ),
            IconButton(
              onPressed: () {
                setState(() => _torchOn = !_torchOn);
                _controller.toggleTorch();
              },
              icon: Icon(
                _torchOn ? Icons.flash_on : Icons.flash_off,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverlay() {
    return Center(
      child: Container(
        width: 250,
        height: 250,
        decoration: BoxDecoration(
          border: Border.all(color: _accentGreen, width: 3),
          borderRadius: BorderRadius.circular(20),
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Align the QR code within the frame to scan',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () {},
                icon: const Icon(Icons.keyboard, color: _accentGreen, size: 18),
                label: const Text('Enter code manually', style: TextStyle(color: _accentGreen)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
