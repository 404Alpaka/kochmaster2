part of 'planning_page.dart';

extension _ProfileViews on _PlanningPageState {
  String get profileName {
    final metadata = widget.user?.userMetadata;
    final firstName = metadata?['first_name'];
    if (firstName is String && firstName.trim().isNotEmpty) {
      return firstName.trim();
    }
    final fullName = metadata?['full_name'];
    if (fullName is String && fullName.trim().isNotEmpty) {
      return fullName.trim();
    }
    return widget.user?.email?.split('@').first ?? 'Gast';
  }

  bool get profileBusy =>
      dataActionBusy ||
      preparedBusy ||
      shoppingTransferBusy ||
      accountPending > 0 ||
      accountLoading ||
      householdBusy ||
      saving ||
      loading;

  Future<void> editAccountProfile() async {
    if (widget.client == null || widget.user == null) return;
    final metadata = widget.user!.userMetadata;
    final firstName = TextEditingController(
      text: metadata?['first_name'] as String? ?? '',
    );
    final lastName = TextEditingController(
      text: metadata?['last_name'] as String? ?? '',
    );
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kontoprofil bearbeiten'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: firstName,
                decoration: const InputDecoration(labelText: 'Vorname'),
              ),
              gap(12),
              TextFormField(
                controller: lastName,
                decoration: const InputDecoration(labelText: 'Nachname'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client!.auth.updateUser(
        UserAttributes(
          data: {
            'first_name': firstName.text.trim(),
            'last_name': lastName.text.trim(),
          },
        ),
      );
      if (!mounted) return;
      await reloadAccountData();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Kontoprofil gespeichert.')));
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
      }
    } finally {
      firstName.dispose();
      lastName.dispose();
    }
  }

  Future<void> changeAccountEmail() async {
    if (widget.client == null || widget.user == null) return;
    final email = TextEditingController(text: widget.user!.email ?? '');
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('E-Mail-Adresse ändern'),
        content: Form(
          key: form,
          child: TextFormField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'E-Mail-Adresse'),
            validator: validateEmail,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Änderung senden'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client!.auth.updateUser(
        UserAttributes(email: email.text.trim()),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Bestätige die Änderung über die E-Mail-Nachricht.'),
        ),
      );
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(authErrorMessage(error))));
      }
    } finally {
      email.dispose();
    }
  }

  Future<void> changeAccountPassword() async {
    if (widget.client == null || widget.user == null) return;
    final oldPassword = TextEditingController();
    final password = TextEditingController();
    final confirmation = TextEditingController();
    String? error;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Passwort ändern'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('password-old'),
                controller: oldPassword,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(labelText: 'Altes Passwort'),
              ),
              gap(12),
              TextFormField(
                key: const ValueKey('password-new'),
                controller: password,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                decoration: const InputDecoration(labelText: 'Neues Passwort'),
              ),
              gap(12),
              TextFormField(
                key: const ValueKey('password-confirmation'),
                controller: confirmation,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                decoration: const InputDecoration(
                  labelText: 'Neues Passwort wiederholen',
                  errorText: null,
                ),
              ),
              if (error != null) ...[
                gap(12),
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () {
                if (oldPassword.text.isEmpty) {
                  setDialogState(
                    () => error = 'Bitte gib dein altes Passwort ein.',
                  );
                  return;
                }
                final validation = validatePassword(
                  password.text,
                  register: true,
                );
                if (validation != null) {
                  setDialogState(() => error = validation);
                } else if (password.text != confirmation.text) {
                  setDialogState(
                    () => error =
                        'Die beiden neuen Passwörter stimmen nicht überein.',
                  );
                } else if (oldPassword.text == password.text) {
                  setDialogState(
                    () => error = 'Das neue Passwort muss sich vom alten Passwort unterscheiden.',
                  );
                } else {
                  Navigator.pop(context, true);
                }
              },
              child: const Text('Ändern'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.client!.auth.signInWithPassword(
        email: widget.user!.email!,
        password: oldPassword.text,
      );
      await widget.client!.auth.updateUser(
        UserAttributes(password: password.text),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Passwort wurde geändert.')));
    } on AuthException catch (error) {
      if (mounted) {
        final message = error.code == 'invalid_credentials'
            ? 'Das alte Passwort ist nicht korrekt.'
            : authErrorMessage(error);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Das Passwort konnte nicht geändert werden. Bitte Verbindung prüfen und erneut versuchen.',
            ),
          ),
        );
      }
    } finally {
      oldPassword.dispose();
      password.dispose();
      confirmation.dispose();
    }
  }

  Future<void> profileRequiresAccount() async {
    if (widget.client != null && widget.user == null) {
      await account();
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Melde dich mit deinem Konto an, um einen Haushalt zu erstellen oder beizutreten.',
        ),
      ),
    );
  }

  Future<void> selectSharedProfile() async {
    if (!accountConnected) {
      await profileRequiresAccount();
      return;
    }
    if (profileBusy) return;
    if (activeHousehold != null) return;
    if (connectedHouseholds.length == 1) {
      await chooseAccountScope(connectedHouseholds.single.id);
      return;
    }
    if (connectedHouseholds.isEmpty) {
      await showModalBottomSheet<void>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.add_home_outlined),
                title: const Text('Haushalt erstellen'),
                onTap: () {
                  Navigator.pop(context);
                  createConnectedHousehold();
                },
              ),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Einladung annehmen'),
                onTap: () {
                  Navigator.pop(context);
                  acceptConnectedInvitation();
                },
              ),
            ],
          ),
        ),
      );
      return;
    }
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Haushalt auswählen'),
        children: [
          for (final household in connectedHouseholds)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, household.id),
              child: Text(household.name),
            ),
        ],
      ),
    );
    if (id != null && mounted) await chooseAccountScope(id);
  }

  Widget profileSectionLabel(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 12, 8, 5),
    child: Text(label, style: homeText(16, weight: FontWeight.w700)),
  );

  Widget profileMenuGroup(List<(IconData, String, VoidCallback?)> entries) =>
      homeSurface(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            children: [
              for (final (index, entry) in entries.indexed) ...[
                if (index > 0)
                  Divider(
                    height: 1,
                    indent: 50,
                    endIndent: 14,
                    color: homeColors.outlineVariant,
                  ),
                InkWell(
                  onTap: entry.$3,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 34),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(17, 6, 14, 6),
                      child: Row(
                        children: [
                          Icon(
                            entry.$1,
                            size: 20,
                            color: entry.$3 == null
                                ? homeColors.onSurfaceVariant
                                : homeGreen,
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: Text(
                              entry.$2,
                              style: homeText(
                                13,
                                weight: FontWeight.w600,
                                color: entry.$3 == null
                                    ? homeColors.onSurfaceVariant
                                    : null,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: homeColors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

  Widget profileSummary() {
    final status = !accountConnected
        ? 'Lokal gespeichert'
        : cloudOffline
        ? 'Offline verfügbar'
        : accountError != null
        ? 'Nicht gespeichert'
        : profileBusy
        ? 'Speichert …'
        : 'Gespeichert';
    final statusIcon = accountError != null
        ? Icons.cloud_off_outlined
        : profileBusy
        ? Icons.sync
        : Icons.check;
    final statusColor = accountError != null ? AppColors.terracotta : homeGreen;
    Widget saved() => Tooltip(
      message: accountConnected
          ? 'Kontodaten aktualisieren'
          : 'Auf diesem Gerät gespeichert',
      child: InkWell(
        onTap: accountConnected && !profileBusy ? reloadAccountData : null,
        child: Container(
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(20),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, color: statusColor, size: 17),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return homeSurface(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 9, 8),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxWidth < 320 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            return Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: homeGreen,
                  child: Text(
                    (profileName.characters.firstOrNull ?? 'G').toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profileName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      gap(2),
                      Text(
                        widget.user?.email ?? 'Nur auf diesem Gerät',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: homeText(12),
                      ),
                      if (widget.user != null) ...[
                        gap(3),
                        Text(
                          'Kundennummer: ${widget.user!.id}',
                          maxLines: compact ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted.copyWith(fontSize: 12),
                        ),
                      ],
                      if (compact) ...[gap(4), saved()],
                    ],
                  ),
                ),
                if (!compact) ...[const SizedBox(width: 12), saved()],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget profilePlanningArea() {
    final blocked = profileBusy || cloudOffline;
    Widget option(bool shared) {
      final selected = (activeHousehold != null) == shared;
      return Expanded(
        child: Semantics(
          selected: selected,
          child: Material(
            shape: const StadiumBorder(),
            color: selected ? homeColors.surface : Colors.transparent,
            elevation: selected ? 2 : 0,
            shadowColor: Colors.black26,
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: blocked
                  ? null
                  : shared
                  ? selectSharedProfile
                  : () async {
                      if (activeHousehold != null) {
                        await chooseAccountScope(null);
                      }
                    },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      shared ? Icons.people_outline : Icons.person_outline,
                      color: homeGreen,
                      size: 20,
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        shared ? 'Gemeinsam' : 'Privat',
                        textAlign: TextAlign.center,
                        style: homeText(
                          13,
                          color: homeGreen,
                          weight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget action(IconData icon, String label, VoidCallback onTap) =>
        TextButton.icon(
          onPressed: blocked
              ? null
              : accountConnected
              ? onTap
              : profileRequiresAccount,
          style: TextButton.styleFrom(
            backgroundColor: homeGreen.withValues(alpha: .06),
            foregroundColor: homeGreen,
            shape: const StadiumBorder(),
            minimumSize: const Size(0, 34),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
            textStyle: homeText(12, weight: FontWeight.w700),
          ),
          icon: Icon(icon, size: 19),
          label: Text(label, textAlign: TextAlign.center),
        );
    return homeSurface(
      child: Padding(
        padding: const EdgeInsets.all(9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: homeColors.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(children: [option(false), option(true)]),
            ),
            gap(7),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: Text(
                activeHousehold == null
                    ? 'Wochenplan und Vorrat sind privat. Favoriten, eigene Rezepte und Ausschlüsse werden nie automatisch geteilt.'
                    : 'Wochenplan und Vorrat gehören zu „${activeHousehold!.name}“. Favoriten, eigene Rezepte und persönliche Ausschlüsse bleiben privat.',
                style: homeText(12, color: homeColors.onSurfaceVariant),
              ),
            ),
            gap(8),
            LayoutBuilder(
              builder: (context, box) {
                final create = action(
                  Icons.add_home_outlined,
                  'Haushalt erstellen',
                  createConnectedHousehold,
                );
                final join = action(
                  Icons.link,
                  'Einladung annehmen',
                  acceptConnectedInvitation,
                );
                if (box.maxWidth <
                    320 * MediaQuery.textScalerOf(context).scale(1)) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [create, gap(6), join],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: create),
                    const SizedBox(width: 6),
                    Expanded(child: join),
                  ],
                );
              },
            ),
            if (activeHousehold != null) ...[
              gap(6),
              Text(
                'Deine Rolle: ${householdRoleLabel(activeHousehold!.role)}',
                style: muted,
              ),
              gap(8),
              profileMenuGroup([
                (
                  Icons.people_outline,
                  'Haushalt verwalten',
                  cloudOffline
                      ? null
                      : () => householdGo(HouseholdScreen.connected),
                ),
                (
                  Icons.tune,
                  'Mitessende & feste Regeln',
                  readOnlyPlanning ? null : editPlanningDiners,
                ),
              ]),
            ],
            if (householdError != null)
              Text(
                householdError!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    );
  }

  Widget profileSignIn() => Container(
    key: const ValueKey('profile-sign-in-card'),
    decoration: BoxDecoration(
      color: const Color(0xff393425),
      borderRadius: BorderRadius.circular(20),
      image: const DecorationImage(
        image: AssetImage('assets/images/profile-tomatoes.png'),
        fit: BoxFit.cover,
        alignment: Alignment.centerRight,
      ),
    ),
    child: Container(
      padding: const EdgeInsets.fromLTRB(21, 12, 21, 11),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          colors: [Color(0xe620220f), Color(0x88301d0d), Color(0x11000000)],
          stops: [0, .48, 1],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Deine Küche\nauf allen Geräten',
            style: homeText(
              20,
              weight: FontWeight.w700,
              color: Colors.white,
            ).copyWith(height: 1.08),
          ),
          gap(6),
          Text(
            'Auf allen Geräten weiterplanen.',
            style: homeText(12, color: Colors.white),
          ),
          gap(10),
          FilledButton.icon(
            key: const ValueKey('profile-sign-in'),
            onPressed: profileBusy ? null : account,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xff17592e),
              shape: const StadiumBorder(),
              textStyle: homeText(13, weight: FontWeight.w700),
              minimumSize: const Size(0, 34),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            ),
            icon: const Icon(Icons.login, size: 19),
            label: const Text(
              'Anmelden oder registrieren',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    ),
  );

  Widget profileSignOut() => OutlinedButton.icon(
    onPressed: profileBusy
        ? null
        : () async {
            if (!accountConnected || await flushAccountData()) await signOut();
          },
    icon: const Icon(Icons.logout, size: 19),
    label: const Text('Abmelden'),
  );

  List<Widget> profileView() {
    final planning = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        profileSectionLabel('Planungsbereich'),
        profilePlanningArea(),
        profileSectionLabel('Meine Einstellungen'),
        profileMenuGroup([
          (
            Icons.restaurant_outlined,
            'Essenspräferenzen',
            readOnlyPlanning ? null : () => editFoodPreferences(),
          ),
          (
            Icons.block_outlined,
            'Ausschlüsse & Abneigungen',
            readOnlyPlanning ? null : () => householdGo(HouseholdScreen.rules),
          ),
          (Icons.receipt_long_outlined, 'Bonhistorie', showReceiptArchive),
          (
            Icons.bar_chart_outlined,
            'Wochenrückblick',
            readOnlyPlanning ? null : () => householdGo(HouseholdScreen.review),
          ),
          (
            Icons.edit_note_outlined,
            admin ? 'Rezepte verwalten' : 'Meine Rezepte',
            () {
              if (admin) {
                manageRecipes();
              } else {
                selectTab(AppSection.recipes);
                showRecipeCollection();
              }
            },
          ),
          if (admin && widget.client != null)
            (
              Icons.inventory_2_outlined,
              'Produktkatalog verwalten',
              cloudOffline
                  ? null
                  : () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => RetailAdminPage(
                          repository: RetailProductRepository(widget.client!),
                          ingredients: {
                            for (final recipe in widget.recipes)
                              for (final i in recipe.ingredients)
                                i.ingredientId: i.name,
                          },
                        ),
                      ),
                    ),
            ),
          (
            Icons.palette_outlined,
            appThemeMode.value == ThemeMode.dark
                ? 'Hellmodus verwenden'
                : 'Dunkelmodus verwenden',
            () {
              final dark = appThemeMode.value != ThemeMode.dark;
              appThemeMode.value = dark ? ThemeMode.dark : ThemeMode.light;
              writeSession('mise-theme-mode', dark ? 'dark' : 'light');
            },
          ),
        ]),
      ],
    );
    final accountSettings = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.user != null) ...[
          profileSectionLabel('Mein Konto'),
          profileMenuGroup([
            (
              Icons.person_outline,
              'Kontoprofil bearbeiten',
              profileBusy || cloudOffline ? null : editAccountProfile,
            ),
            (
              Icons.email_outlined,
              'E-Mail-Adresse ändern',
              profileBusy || cloudOffline ? null : changeAccountEmail,
            ),
            (
              Icons.password_outlined,
              'Passwort ändern',
              profileBusy || cloudOffline ? null : changeAccountPassword,
            ),
          ]),
        ],
        profileSectionLabel('Daten & Datenschutz'),
        profileMenuGroup([
          (
            Icons.download_outlined,
            'Meine Daten exportieren',
            profileBusy || cloudOffline ? null : exportAccountData,
          ),
          (
            Icons.delete_outline,
            'Lokale App-Daten entfernen',
            profileBusy ? null : clearLocalData,
          ),
          if (accountConnected)
            (
              Icons.cloud_off_outlined,
              'Meine Cloud-Daten zurücksetzen',
              profileBusy || cloudOffline ? null : resetCloudData,
            ),
          if (accountConnected)
            (
              Icons.person_remove_outlined,
              'Konto endgültig löschen',
              profileBusy || cloudOffline ? null : deleteOwnAccount,
            ),
          if (!accountConnected && widget.client == null)
            (
              Icons.people_outline,
              'Haushalts-Demo ansehen',
              () => householdGo(HouseholdScreen.household),
            ),
        ]),
        if (widget.user != null && widget.client != null) ...[
          gap(20),
          profileSignOut(),
        ],
      ],
    );
    return [
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profil',
                      style: homeText(26, weight: FontWeight.w700),
                    ),
                    Text(
                      'Deine Planung, Vorlieben und dein Konto.',
                      style: homeText(12, color: homeColors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              gap(13),
              if (widget.user == null && widget.client != null) ...[
                profileSignIn(),
                gap(8),
              ],
              profileSummary(),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 760) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: planning),
                        const SizedBox(width: 24),
                        Expanded(flex: 2, child: accountSettings),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [planning, accountSettings],
                  );
                },
              ),
              gap(12),
            ],
          ),
        ),
      ),
    ];
  }
}
