import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:barcode_widget/barcode_widget.dart';

import 'HomeTabNavigator.dart';
import 'profile.dart';

class ProductDetailsPage1 extends StatefulWidget {
  final String upc;

  const ProductDetailsPage1({super.key, required this.upc});

  @override
  State<ProductDetailsPage1> createState() => _ProductDetailsPageState();
}

class _ProductDetailsPageState extends State<ProductDetailsPage1> {
  Map<String, dynamic>? product;
  bool _isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    fetchProductDetails(widget.upc);
  }

  Future<void> fetchProductDetails(String upc) async {
    final url = Uri.parse('https://api.upcitemdb.com/prod/trial/lookup?upc=$upc');
    try {
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['items'] != null && data['items'].isNotEmpty) {
          setState(() {
            product = data['items'][0];
            _isLoading = false;
          });
        } else {
          setState(() {
            errorMessage = 'No details found for this product.';
            _isLoading = false;
          });
        }
      } else {
        setState(() {
          errorMessage = 'Unable to get product info. Please try again.';
          _isLoading = false;
        });
      }
    } catch (e) {
      setState(() {
        errorMessage = 'Check your internet connection and try again.';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async {
        Navigator.of(context).pop();
        return false;
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.black),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: const Text('Product Details', style: TextStyle(color: Colors.black)),
        ),
        body: _isLoading
            ? buildLoadingUI()
            : errorMessage != null
            ? buildErrorUI(errorMessage!)
            : buildProductDetailsUI(),
        bottomNavigationBar: BottomAppBar(
          color: Colors.white,
          child: Container(
            height: 70,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                GestureDetector(
                  onTap: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => HomeTabNavigator()),
                          (route) => false,
                    );
                    Future.delayed(Duration.zero, () {
                      HomeTabNavigator.globalKey.currentState?.goToHistoryTab();
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(FontAwesomeIcons.clock, color: Colors.grey),
                      Text("History", style: TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                ),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0092B4),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: IconButton(
                      icon: Icon(Icons.qr_code_scanner, color: Colors.white, size: 28),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (_) => HomeTabNavigator()),
                          (route) => false,
                    );
                    Future.delayed(Duration.zero, () {
                      HomeTabNavigator.globalKey.currentState?.goToProfileTab();
                    });
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(FontAwesomeIcons.link, color: Colors.grey),
                      Text("Connect", style: TextStyle(fontSize: 10, color: Colors.grey)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget buildLoadingUI() {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: h * 0.08,
            width: h * 0.08,
            child: CircularProgressIndicator(strokeWidth: 5, color: Colors.deepPurple),
          ),
          const SizedBox(height: 20),
          Text(
            'Fetching product details...',
            style: TextStyle(fontSize: w * 0.045, fontWeight: FontWeight.w500, color: Colors.grey[700]),
          ),
        ],
      ),
    );
  }
  Widget buildErrorUI(String message) {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;

    bool isNoProductFound = message == 'No details found for this product.';

    return Center(
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: w * 0.06, vertical: h * 0.04),
        margin: EdgeInsets.symmetric(horizontal: w * 0.08),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 12,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Barcode display

            // Error icon
            Icon(Icons.error_outline, color: Colors.red[400], size: h * 0.08),
            const SizedBox(height: 12),



            // Error message
            Text(
              message,
              style: TextStyle(
                fontSize: w * 0.045,
                color: Colors.black87,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            BarcodeWidget(
              barcode: Barcode.code128(),
              data: widget.upc,
              width: w * 0.6,
              height: 70,
              drawText: true,
            ),
            const SizedBox(height: 20),

            // Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  if (isNoProductFound) {
                    Navigator.of(context).pop(); // Go back to scanner
                  } else {
                    setState(() {
                      _isLoading = true;
                      errorMessage = null;
                    });
                    fetchProductDetails(widget.upc);
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: isNoProductFound ? Colors.teal : Colors.deepPurple,
                  foregroundColor: Colors.white,
                  padding: EdgeInsets.symmetric(vertical: h * 0.015),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: Icon(isNoProductFound ? Icons.camera_alt_outlined : Icons.refresh),
                label: Text(
                  isNoProductFound ? 'Scan Again' : 'Try Again',
                  style: TextStyle(fontSize: w * 0.04),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }



  Widget buildProductDetailsUI() {
    final w = MediaQuery.of(context).size.width;
    final h = MediaQuery.of(context).size.height;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: w * 0.04, vertical: h * 0.01),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: h * 0.02),

          // Tappable Product Image
          Center(
            child: GestureDetector(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => FullScreenImagePage(
                    imageUrl: product!['images'] != null && product!['images'].isNotEmpty
                        ? product!['images'][0]
                        : 'https://via.placeholder.com/150',
                  ),
                ));
              },
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  // boxShadow: [BoxShadow(color: Colors.grey.withOpacity(0.3), spreadRadius: 4, blurRadius: 8, offset: Offset(0,4))],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    product!['images'] != null && product!['images'].isNotEmpty
                        ? product!['images'][0]
                        : 'https://via.placeholder.com/150',
                    height: h * 0.2,
                    width: w * 0.5,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),

          SizedBox(height: h * 0.025),

          // Tappable Barcode
          Center(
            child: GestureDetector(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => FullScreenBarcodePage(data: widget.upc),
                ));
              },
              child: BarcodeWidget(
                barcode: Barcode.code128(),
                data: widget.upc,
                width: w * 0.6,
                height: 70,
                drawText: true,
              ),
            ),
          ),

          SizedBox(height: h * 0.03),

          Padding(
            padding: EdgeInsets.only(left: w * 0.05),
            child: Column(
              children: [
                InfoRow(label: 'Product', value: product!['title'] ?? 'N/A'),
                InfoRow(label: 'Brand', value: product!['brand'] ?? 'N/A'),
                InfoRow(label: 'Category', value: product!['category'] ?? 'N/A'),
                InfoRow(label: 'Region', value: 'Unknown'),
                InfoRow(label: 'Description', value: product!['description'] ?? 'N/A'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 90, child: Text('$label:', style: const TextStyle(fontWeight: FontWeight.bold))),
            Expanded(child: Text(value)),
          ],
        ),
      ),
    );
  }
}

/// Fullscreen image viewer
class FullScreenImagePage extends StatelessWidget {
  final String imageUrl;
  const FullScreenImagePage({super.key, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          minScale: 0.5,
          maxScale: 3.0,
          child: Image.network(imageUrl),
        ),
      ),
    );
  }
}

/// Fullscreen barcode viewer
class FullScreenBarcodePage extends StatelessWidget {
  final String data;
  const FullScreenBarcodePage({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
      body: Center(
        child: InteractiveViewer(
          panEnabled: true,
          minScale: 0.5,
          maxScale: 3.0,
          child: BarcodeWidget(
            barcode: Barcode.code128(),
            data: data,
            width: MediaQuery.of(context).size.width * 0.9,
            height: MediaQuery.of(context).size.width * 0.4,
            drawText: true,
            color: Colors.white,
            backgroundColor: Colors.black,
          ),
        ),
      ),
    );
  }
}