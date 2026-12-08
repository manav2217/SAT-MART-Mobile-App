import 'package:flutter/material.dart';
import 'package:sat_core/sat_core.dart';

/// Tappable search field look-alike that opens the search screen.
class SearchPill extends StatelessWidget {
  final VoidCallback onTap;
  const SearchPill({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const StadiumBorder(side: BorderSide(color: SatColors.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: const SizedBox(
          height: 50,
          child: Row(
            children: [
              SizedBox(width: 18),
              Icon(Icons.search, color: SatColors.teal),
              SizedBox(width: 12),
              Expanded(
                child: Text('Search atta, dal, lipstick, shampoo…',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: SatFonts.body,
                        fontSize: 15,
                        color: SatColors.faint)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
