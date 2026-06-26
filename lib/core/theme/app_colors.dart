import 'package:flutter/material.dart';

abstract final class AppColors {
  // backgrounds
  static const bg      = Color(0xFF1A1713);
  static const deep    = Color(0xFF14110D);
  static const inset   = Color(0xFF201D18);
  static const surface  = Color(0xFF232019);
  static const surface2 = Color(0xFF2A2620);

  // borders
  static const border  = Color(0xFF2E2A25);
  static const border2 = Color(0xFF34302A);
  static const border3 = Color(0xFF3A352D);

  // text
  static const text      = Color(0xFFEFE9E0);
  static const textSoft  = Color(0xFFE7E1D7);
  static const text2     = Color(0xFFCFC8BD);
  static const text3     = Color(0xFFB3ACA1);
  static const textMut   = Color(0xFF9D968B);
  static const textDim2  = Color(0xFF8F897E);
  static const textDim   = Color(0xFF6E685F);
  static const textFaint = Color(0xFF5C574F);

  // accent
  static const accent   = Color(0xFFD4B483);
  static const onAccent = Color(0xFF1A1713);

  // semantic
  static const offlineGreen  = Color(0xFF8FB98A);
  static const greenSurf     = Color(0xFF1F2A20);
  static const greenBorder   = Color(0xFF2D3A2E);
  static const coral         = Color(0xFFCF6A5C);
  static const coralSurf     = Color(0xFF3A201C);
  static const coralBorder   = Color(0xFF45302C);

  // categories (übereinstimmend mit domain/models/category.dart defaultCategories)
  static const catMentalHealth = Color(0xFFEC9AB8);
  static const catWork         = Color(0xFF6BA3D6);
  static const catFamily       = Color(0xFF7BC47F);
  static const catRelations    = Color(0xFF9B7EC8);
  static const catBody         = Color(0xFF4DBDBD);
  static const catFinance      = Color(0xFFCCBB44);
  static const catMisc         = Color(0xFF888888);
}
