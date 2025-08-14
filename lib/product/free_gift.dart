import 'package:blissbeauty/provider/cart_model.dart';
import 'package:flutter/material.dart';
import 'package:graphql_flutter/graphql_flutter.dart';
import 'package:provider/provider.dart';

class FreeGiftSelector extends StatefulWidget {
  const FreeGiftSelector({super.key});

  @override
  State<FreeGiftSelector> createState() => _FreeGiftSelectorState();
}

class _FreeGiftSelectorState extends State<FreeGiftSelector> {
  // One selected gift per tier
  Map<double, String?> selectedVariantIdPerTier = {};
  final List<double> giftThresholds = [50, 100, 150, 250, 350];
  Map<double, List<Map>> tieredGifts = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeGiftSelection();
    });
  }

  void _initializeGiftSelection() {
    final cart = context.read<CartModel>().cart;
    if (cart == null) return;

    final lines = cart['lines']['edges'] ?? [];
    for (var edge in lines) {
      final product = edge['node']['merchandise']['product'];
      final tags = product['tags'] ?? [];
      if (tags.contains('freegift')) {
        final variantId = edge['node']['merchandise']?['id'];
        final minAmount = double.tryParse(
            edge['node']['merchandise']?['metafield']?['value'] ?? '0') ??
            0.0;
        if (variantId != null) selectedVariantIdPerTier[minAmount] = variantId;
      }
    }
  }

  // Remove gifts that no longer meet tier requirements
  Future<void> _checkGiftEligibility(double cartSubtotal) async {
    final cartModel = context.read<CartModel>();
    final tiersToRemove = selectedVariantIdPerTier.keys
        .where((tier) => cartSubtotal < tier)
        .toList();

    for (var tier in tiersToRemove) {
      final variantId = selectedVariantIdPerTier[tier];
      if (variantId != null) {
        final lines = cartModel.cart?['lines']?['edges'] ?? [];
        for (var edge in lines) {
          final merchId = edge['node']['merchandise']['id'];
          if (merchId == variantId) {
            await cartModel.cartLinesRemove(context, [edge['node']['id']]);
            break;
          }
        }
      }
      selectedVariantIdPerTier.remove(tier);
    }
  }

  // Add gift for a tier, remove previous if exists
  Future<void> _selectGift(double tierAmount, String variantId) async {
    final cartModel = context.read<CartModel>();

    // Remove previous gift for this tier
    final previousVariantId = selectedVariantIdPerTier[tierAmount];
    if (previousVariantId != null && previousVariantId != variantId) {
      final lines = cartModel.cart?['lines']?['edges'] ?? [];
      for (var edge in lines) {
        if (edge['node']['merchandise']['id'] == previousVariantId) {
          await cartModel.cartLinesRemove(context, [edge['node']['id']]);
          break;
        }
      }
    }

    // Add the new gift
    await cartModel.cartLinesAdd(context, [
      {'merchandiseId': variantId, 'quantity': 1}
    ]);

    setState(() {
      selectedVariantIdPerTier[tierAmount] = variantId;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cartModel = context.watch<CartModel>();
    final cartSubtotal = double.tryParse(
        cartModel.cart?['cost']?['subtotalAmount']?['amount'] ?? '0.0') ??
        0.0;

    // Auto-remove gifts if subtotal decreases
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkGiftEligibility(cartSubtotal);
    });

    return Query(
      options: QueryOptions(
        document: gql(r'''
          query GetGiftProducts {
            products(first: 50, query: "tag:freegift") {
              edges {
                node {
                  id
                  title
                  tags
                  images(first: 1) {
                    edges {
                      node {
                        transformedSrc
                      }
                    }
                  }
                  variants(first: 1) {
                    edges {
                      node {
                        id
                      }
                    }
                  }
                  metafield(namespace: "freegift", key: "minAmount") {
                    value
                  }
                }
              }
            }
          }
        '''),
      ),
      builder: (result, {fetchMore, refetch}) {
        if (result.isLoading) return const Center(child: CircularProgressIndicator());
        if (result.hasException) return const Center(child: Text("Error loading gifts"));

        // Organize gifts by tier
        tieredGifts.clear();
        for (var edge in result.data?['products']['edges'] ?? []) {
          final node = edge['node'];
          final minAmount = double.tryParse(node['metafield']?['value'] ?? '0') ?? 0;
          if (!tieredGifts.containsKey(minAmount)) tieredGifts[minAmount] = [];
          tieredGifts[minAmount]!.add(node);
        }

        // Determine next tier for progress display
        double? nextTier = giftThresholds.firstWhere(
                (t) => t > cartSubtotal,
            orElse: () => 0);
        double progress = nextTier > 0
            ? (cartSubtotal / nextTier).clamp(0.0, 1.0)
            : 1.0;

        return Scaffold(
          appBar: AppBar(title: const Text("Select Your Free Gifts")),
          body: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Column(
              children: [
                if (nextTier > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 8,
                      backgroundColor: Colors.grey[300],
                      color: Colors.green,
                    ),
                  ),
                Expanded(
                  child: ListView(
                    children: giftThresholds.map((tierAmount) {
                      final isUnlocked = cartSubtotal >= tierAmount;
                      final tierGifts = tieredGifts[tierAmount] ?? [];
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 6),
                        child: ExpansionTile(
                          title: Text(
                              "Tier ${giftThresholds.indexOf(tierAmount) + 1} - Spend \$${tierAmount.toStringAsFixed(2)}"),
                          subtitle: isUnlocked
                              ? const Text("Unlocked!")
                              : Text(
                              "Spend \$${(tierAmount - cartSubtotal).toStringAsFixed(2)} more to unlock"),
                          initiallyExpanded: isUnlocked,
                          children: isUnlocked
                              ? tierGifts.map((gift) {
                            final variantId =
                            gift['variants']['edges'][0]['node']['id'];
                            final image = gift['images']['edges'].isNotEmpty
                                ? gift['images']['edges'][0]['node']['transformedSrc']
                                : null;
                            return ListTile(
                              leading: image != null
                                  ? Image.network(image,
                                  width: 50, height: 50, fit: BoxFit.cover)
                                  : const Icon(Icons.card_giftcard),
                              title: Text(gift['title']),
                              trailing: Radio<String>(
                                value: variantId,
                                groupValue: selectedVariantIdPerTier[tierAmount],
                                onChanged: (val) {
                                  if (val != null) _selectGift(tierAmount, val);
                                },
                              ),
                              onTap: () => _selectGift(tierAmount, variantId),
                            );
                          }).toList()
                              : [const SizedBox.shrink()],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text("Add Selected Gifts"),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      textStyle: const TextStyle(fontSize: 16),
                    ),
                    onPressed: selectedVariantIdPerTier.isEmpty
                        ? null
                        : () async {
                      final cartModel = context.read<CartModel>();
                      // Remove old gifts if subtotal drops
                      await _checkGiftEligibility(cartSubtotal);
                      if (mounted) Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
