const double kIvaRate = 0.21;

double conIva(num base) => base.toDouble() * (1.0 + kIvaRate);
double sinIva(num totalConIva) => totalConIva.toDouble() / (1.0 + kIvaRate);
double ivaDeTotal(num totalConIva) => totalConIva.toDouble() - sinIva(totalConIva);

String fmtEuro(num value, {bool decimals = true}) {
  final fixed = decimals
      ? value.toDouble().toStringAsFixed(2)
      : value.toDouble().toStringAsFixed(0);
  return '${fixed.replaceAll('.', ',')} €';
}
