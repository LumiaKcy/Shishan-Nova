import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const officialPhoneAllowlist = <String>{
  '027-87671141',
  '027-87671142',
  '027-87671181',
  '027-87280875',
  '027-87284389',
};

const _officialChannel = MethodChannel('dev.shishan.campus/official_links');

Future<void> _showCopyFallbackDialog(
  BuildContext context, {
  required String title,
  required String message,
  required String value,
  required String copyLabel,
}) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: SelectableText(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: const Text('关闭'),
        ),
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: value));
            if (dialog.mounted) Navigator.pop(dialog);
          },
          child: Text(copyLabel),
        ),
      ],
    ),
  );
}

Future<void> openOfficialLink(BuildContext context, String address) async {
  final uri = Uri.tryParse(address);
  if (uri == null ||
      uri.scheme != 'https' ||
      !(uri.host == 'hzau.edu.cn' || uri.host.endsWith('.hzau.edu.cn')) ||
      uri.userInfo.isNotEmpty) {
    return;
  }
  try {
    if (await _officialChannel.invokeMethod<bool>('open', {
          'url': uri.toString(),
        }) ==
        true) {
      return;
    }
  } catch (_) {
    /* Let the user copy the official address if no browser exists. */
  }
  if (!context.mounted) return;
  await _showCopyFallbackDialog(
    context,
    title: '在浏览器中打开',
    message: '暂时无法打开浏览器，可复制地址后访问：\n$address',
    value: address,
    copyLabel: '复制地址',
  );
}

Future<void> dialOfficialPhone(BuildContext context, String phone) async {
  if (!officialPhoneAllowlist.contains(phone)) return;
  try {
    if (await _officialChannel.invokeMethod<bool>('dial', {'phone': phone}) ==
        true) {
      return;
    }
  } catch (_) {
    /* Fall back to copyable phone dialog when no dialer is present. */
  }
  if (!context.mounted) return;
  await _showCopyFallbackDialog(
    context,
    title: '拨打官方电话',
    message: '暂时无法打开系统拨号盘，可复制号码后拨打：\n$phone',
    value: phone,
    copyLabel: '复制号码',
  );
}
