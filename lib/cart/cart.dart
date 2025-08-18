import 'package:blissbeauty/cart/cart_checkout.dart';
import 'package:blissbeauty/cart/cart_empty.dart';
import 'package:blissbeauty/cart/cart_line_item.dart';
import 'package:blissbeauty/product/free_gift.dart';
import 'package:blissbeauty/provider/cart_model.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class CartPage extends StatefulWidget {
  const CartPage({super.key});

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  late CartModel cartModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      cartModel = context.read<CartModel>();
      cartModel.addListener(_cartListener);
      await cartModel.getCart(context);
    });
  }

  void _cartListener() {
    _removeGiftIfBelowMin();
  }

  Future<void> _removeGiftIfBelowMin() async {
    if (!mounted) return;

    final cartModel = context.read<CartModel>();
    final subtotal =
        double.tryParse(
          cartModel.cart?['cost']?['subtotalAmount']?['amount'] ?? '0.0',
        ) ??
        0.0;

    final lines = cartModel.cart?['lines']?['edges'] ?? [];
    bool removed = false;

    for (var edge in lines) {
      final merchandise = edge['node']['merchandise'];
      final product = merchandise['product'];
      final tags = product['tags'] ?? [];

      if (tags.contains('freegift')) {
        final minAmount =
            double.tryParse(merchandise['metafield']?['value'] ?? '0') ?? 0.0;
        if (subtotal < minAmount) {
          final cartLineId = edge['node']['id'];
          if (!mounted) return; // check again before async
          await cartModel.cartLinesRemove(context, [cartLineId]);
          removed = true;
        }
      }
    }

    if (removed && mounted) {
      await cartModel.getCart(context);
    }
  }

  @override
  void dispose() {
    cartModel.removeListener(_cartListener); // safe
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cartModel = context.watch<CartModel>();
    final subtotal =
        double.tryParse(
          cartModel.cart?['cost']?['subtotalAmount']?['amount'] ?? '0.0',
        ) ??
        0.0;

    if (cartModel.count == 0) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cart')),
        body: const CartEmpty(),
      );
    }

    final List<double> giftThresholds = [50, 100, 150, 250, 350];
    final bool showGiftButton = giftThresholds.any((amt) => subtotal >= amt);

    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 16),
              children: [
                for (dynamic edge in cartModel.cart!['lines']['edges']) ...{
                  Builder(
                    builder: (_) {
                      return CartLineItem(
                        key: Key(edge['node']['id']),
                        lineItem: edge['node'],
                      );
                    },
                  ),
                }
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: ElevatedButton(
              onPressed: () {
                if (!mounted) return;
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FreeGiftSelector()),
                );
              },
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(45),
              ),
              child: const Text("Select Your Free Gift"),
            ),
          ),
          const Divider(height: 1, color: Colors.grey),
          Container(
            color: Theme.of(context).primaryColor.withOpacity(.1),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            width: MediaQuery.of(context).size.width,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Subtotal:', style: TextStyle(fontSize: 16)),
                    Text(
                      '\$${cartModel.cart?['cost']?['subtotalAmount']?['amount'] ?? '0.00'}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ElevatedButton(
                  onPressed: () async {
                    await Future.delayed(const Duration(milliseconds: 200));
                    if (!mounted) return;
                    Navigator.of(context).push(
                      MaterialPageRoute(builder: (context) => CheckoutPage()),
                    );
                  },
                  style: ButtonStyle(
                    padding: MaterialStateProperty.all(
                      const EdgeInsets.symmetric(vertical: 10),
                    ),
                    backgroundColor: MaterialStateProperty.all(
                      Theme.of(context).primaryColor,
                    ),
                    foregroundColor: MaterialStateProperty.all(Colors.white),
                    overlayColor: MaterialStateProperty.all(
                      Colors.white.withOpacity(.25),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_outline_rounded, size: 20),
                      SizedBox(width: 8),
                      Text('Checkout', style: TextStyle(fontSize: 16)),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Taxes & Shipping calculated at checkout',
                  style: TextStyle(fontSize: 12, color: Colors.blueGrey),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
