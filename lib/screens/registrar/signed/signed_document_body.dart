part of 'signed_document_screen.dart';

extension _SignedDocumentBody on _SignedDocumentScreenState {
  Widget _buildBody(SignedDocument d) {
    final access = StaffAccess.of(context);
    final me = _me ?? '';
    final account = context.read<AuthProvider>().staffAccount;
    final document = ResultDocumentJson.fromJsonText(d.content);
    final style = Theme.of(context).textTheme;
    final open = !d.isReleased;
    final canEdit = access.isRegistrarDuty && !d.isReleased;
    final canSignAsRegistrar = access.isRegistrar &&
        open &&
        !d.signedBy(me) &&
        (d.status == SignedDocumentStatus.draft ||
            d.status == SignedDocumentStatus.awaitingSignature);
    final canSignAsSigner = access.isPrincipalLevel &&
        d.signerUid == me &&
        d.status == SignedDocumentStatus.awaitingSignature &&
        !d.signedBy(me);
    final signerSigned = d.signerUid != null && d.signedBy(d.signerUid!);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${d.studentName} (${d.studentNumber})', style: style.titleMedium),
        const SizedBox(height: 4),
        Text('Status: ${d.status.label}'),
        if (d.signerName != null) Text('Second signer: ${d.signerName}'),
        if (d.status == SignedDocumentStatus.returned &&
            (d.returnReason ?? '').isNotEmpty) ...[
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.undo),
              title: const Text('Returned'),
              subtitle: Text(d.returnReason!),
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (d.preparedBy != null)
          Text('Prepared by ${d.preparedBy!.line()} (typed signature)'),
        if (d.verifiedBy != null)
          Text('Verified by ${d.verifiedBy!.line()}'),
        const SizedBox(height: 8),
        Text('Signatures', style: style.titleSmall),
        if (d.signatures.isEmpty) const Text('Nobody has signed yet.'),
        for (final s in d.signatures)
          Text('${s.printedName}, ${s.position}'
              '${s.signedAt == null ? '' : ', ${DateFormat('d MMM yyyy').format(s.signedAt!)}'}'
              '${s.type == null ? '' : ' (${s.type!.wire})'}'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canSignAsRegistrar || canSignAsSigner)
              FilledButton.icon(
                onPressed: _busy ? null : () => _sign(d, account),
                icon: const Icon(Icons.draw),
                label: const Text('Sign'),
              ),
            if (canSignAsSigner)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _return(d, account),
                icon: const Icon(Icons.undo),
                label: const Text('Return with a reason'),
              ),
            if (canEdit)
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _edit(d),
                icon: const Icon(Icons.edit),
                label: const Text('Edit'),
              ),
            if (access.isRegistrar && open) ...[
              if (!signerSigned)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _addSigner(d, account),
                  icon: const Icon(Icons.person_add),
                  label: Text(d.signerUid == null
                      ? 'Add signer'
                      : 'Change signer'),
                ),
              if (d.signerUid != null && !signerSigned)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _removeSigner(d),
                  icon: const Icon(Icons.person_remove),
                  label: const Text('Remove signer'),
                ),
              if (d.isFullySigned(me) &&
                  d.status != SignedDocumentStatus.returned)
                FilledButton.icon(
                  onPressed: _busy ? null : () => _release(d),
                  icon: const Icon(Icons.send),
                  label: const Text('Release'),
                ),
              TextButton.icon(
                onPressed: _busy ? null : () => _delete(d),
                icon: const Icon(Icons.delete_outline),
                label: const Text('Delete'),
              ),
            ],
            if (d.isReleased && (access.isRegistrar || access.isPrincipalLevel))
              FilledButton.icon(
                onPressed: _busy ? null : () => _savePdf(d, document),
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Save PDF'),
              ),
          ],
        ),
        if (!d.isReleased && access.isRegistrar && !d.isFullySigned(me))
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'It can be released once you and any chosen signer have signed.',
            ),
          ),
        if (!d.isReleased && access.isRegistrarDuty && !access.isRegistrar)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Only the Registrar signs and releases it. Editing it clears '
              'every signature.',
            ),
          ),
        const Divider(height: 32),
        Text(document.title, style: style.titleMedium),
        for (final detail in document.details)
          if (detail.value.trim().isNotEmpty)
            Text('${detail.label}: ${detail.value}'),
        for (final section in document.sections) ...[
          const SizedBox(height: 12),
          Text(section.heading, style: style.titleSmall),
          for (final r in section.rows)
            Text('${r.unit}: ${r.coursework} ${r.uhpab} ${r.grade} ${r.points}'
                .replaceAll(RegExp(r' +'), ' ')),
          if (section.summary.isNotEmpty) Text(section.summary),
        ],
      ],
    );
  }
}
