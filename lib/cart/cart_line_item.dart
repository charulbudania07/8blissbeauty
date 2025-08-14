import 'package:blissbeauty/provider/cart_model.dart';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';

class CartLineItem extends StatefulWidget {
  final Map lineItem;

  const CartLineItem({super.key, required this.lineItem});

  @override
  State<CartLineItem> createState() => _CartLineItemState();
}

class _CartLineItemState extends State<CartLineItem> {
  bool _cardLoading = false;
  late int _qty;
  late TextEditingController _qtyController;

  @override
  void initState() {
    super.initState();
    _qty = widget.lineItem['quantity'] ?? 1;
    _qtyController = TextEditingController(text: _qty.toString());

  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  Future<void> _updateQuantity(int qty) async {
    if (qty < 1) return; // Prevent quantity below 1
    setState(() {
      _cardLoading = true;
      _qty = qty;
      _qtyController.text = qty.toString();
    });

    await context.read<CartModel>().cartLinesUpdate(
      context,
      widget.lineItem['id'],
      qty,
    );

    setState(() {
      _cardLoading = false;
    });
  }

  Future<void> _deleteItem() async {
    final cartLineId = widget.lineItem['id'];
    await context.read<CartModel>().cartLinesRemove(context, [cartLineId]);
  }

  @override
  Widget build(BuildContext context) {
    final merchandise = widget.lineItem['merchandise'] ?? {};
    final product = merchandise['product'] ?? {};
    final image = merchandise['image'] ?? {};
    final cost = widget.lineItem['cost']?['amountPerQuantity'] ?? {};

    return Dismissible(
      key: Key(widget.lineItem['id'] ?? UniqueKey().toString()),
      onDismissed: (_) => _deleteItem(),
      direction: DismissDirection.endToStart,
      background: Container(
        color: Colors.red.shade700,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        margin: const EdgeInsets.all(6),
        child: const Icon(Icons.delete, color: Colors.white),
      ),
      child: AnimatedOpacity(
        opacity: _cardLoading ? 0.3 : 1,
        duration: const Duration(milliseconds: 200),
        child: Card(
          margin: const EdgeInsets.all(6),
          child: Row(
            children: [
              // Product Image
              SizedBox(
                width: MediaQuery.of(context).size.width / 3.5,
                height: MediaQuery.of(context).size.width / 3.5,
                child: CachedNetworkImage(
                  imageUrl: image['transformedSrc'] ?? '',
                  placeholder: (_, __) => Container(color: Colors.grey.shade100),
                  errorWidget: (_, __, ___) => Container(
                    color: Colors.grey.shade100,
                    child: const Icon(Icons.image_not_supported, color: Colors.grey),
                  ),
                  fit: BoxFit.cover,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Title & Price
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              product['title'] ?? 'Unknown Product',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            '\$${cost['amount'] ?? '0.00'}',
                            style: const TextStyle(color: Colors.blueGrey),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        merchandise['title'] ?? '',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      // Quantity selector
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove),
                            onPressed: () => _updateQuantity(_qty - 1),
                          ),
                          SizedBox(
                            width: 40,
                            child: TextField(
                              controller: _qtyController,
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              onChanged: (val) {
                                if (val.isNotEmpty && int.tryParse(val) != null) {
                                  final qty = int.parse(val);
                                  _updateQuantity(qty);
                                }
                              },
                              decoration: const InputDecoration(border: InputBorder.none),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add),
                            onPressed: () => _updateQuantity(_qty + 1),
                          ),
                          // Delete button
                          IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: _deleteItem,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
