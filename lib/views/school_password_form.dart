import 'package:flutter/material.dart';

class SchoolPasswordForm extends StatefulWidget {
  const SchoolPasswordForm({
    super.key,
    required this.account,
    required this.password,
    required this.ready,
    required this.submitting,
    required this.onSubmit,
    required this.onOpenPage,
    this.error = '',
  });

  /// 由外层保管，表单被进度页或学校网页临时替换时，填好的内容不会丢。
  final TextEditingController account, password;

  /// 学校返回的登录失败原因。
  final String error;

  final bool ready;
  final bool submitting;
  final void Function(String account, String password) onSubmit;
  final VoidCallback? onOpenPage;

  @override
  State<SchoolPasswordForm> createState() => _SchoolPasswordFormState();
}

class _SchoolPasswordFormState extends State<SchoolPasswordForm> {
  final _form = GlobalKey<FormState>();
  bool _obscure = true;

  void _submit() {
    if (!widget.ready || widget.submitting || !_form.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    widget.onSubmit(widget.account.text.trim(), widget.password.text);
  }

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '华农统一身份认证',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: widget.account,
                  decoration: const InputDecoration(
                    labelText: '学校账号',
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.next,
                  enabled: !widget.submitting,
                  validator: (text) =>
                      text?.trim().isNotEmpty == true ? null : '请输入学校账号',
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: widget.password,
                  decoration: InputDecoration(
                    labelText: '密码',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _obscure ? '显示密码' : '隐藏密码',
                      onPressed: () => setState(() => _obscure = !_obscure),
                      icon: Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  enabled: !widget.submitting,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (text) =>
                      text?.isNotEmpty == true ? null : '请输入密码',
                ),
                if (widget.error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    widget.error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: widget.ready && !widget.submitting
                      ? _submit
                      : null,
                  child: Text(
                    widget.submitting
                        ? '学校正在验证…'
                        : widget.ready
                        ? '登录'
                        : '正在连接学校…',
                  ),
                ),
                TextButton(
                  onPressed: widget.submitting ? null : widget.onOpenPage,
                  child: const Text('在学校页面登录'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
