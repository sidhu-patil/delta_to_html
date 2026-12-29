/// Rejects URLs that can run scripts. `data:` is only allowed for [dataType].
bool isSafeUrl(String url, {String? dataType}) {
  //~ Browsers ignore whitespace and control characters inside the scheme
  final String normalized =
      url.replaceAll(RegExp(r'[\x00-\x20\x7f]'), '').toLowerCase();
  if (normalized.startsWith('javascript:') ||
      normalized.startsWith('vbscript:')) {
    return false;
  }
  return !normalized.startsWith('data:') ||
      (dataType != null && normalized.startsWith('data:$dataType/'));
}
