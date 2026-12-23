part of 'planning_page.dart';

// The auth scope replaces PlanningPage after sign-in. Keep only the target tab
// in memory, scoped to this Supabase client, never a camera or write action.
final _afterSignIn = Expando<AppSection>();

extension _GuestAccess on _PlanningPageState {
  bool get isGuest => widget.client != null && widget.user == null;

  bool promptGuest(AppSection destination) {
    if (!isGuest) return false;
    unawaited(loginFor(destination));
    return true;
  }

  Future<void> loginFor(AppSection destination) async {
    final client = widget.client;
    if (client == null || !isGuest || _afterSignIn[client] != null) return;
    _afterSignIn[client] = destination;
    try {
      await account();
    } finally {
      if (client.auth.currentUser == null) _afterSignIn[client] = null;
    }
  }

  Widget guestArea() {
    final stock = tab == AppSection.pantry;
    final planning = tab == AppSection.plan;
    final colors = Theme.of(context).colorScheme;
    final title = stock
        ? 'Dein Vorrat'
        : planning
        ? 'Dein Wochenplan'
        : 'Dein Einkauf';
    final images = homeInspirationRecipes
        .where((r) => recipeImageSource(r) != null)
        .take(2)
        .toList();
    final height = (MediaQuery.sizeOf(context).height * .32)
        .clamp(170.0, 320.0)
        .toDouble();
    void signIn() => loginFor(tab);
    return Scaffold(
      backgroundColor: colors.primaryContainer,
      extendBody: true,
      bottomNavigationBar: AppBottomNavigation(
        selectedTab: tab.index,
        onSelect: (index) => selectTab(AppSection.values[index]),
      ),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                    child: kitchenHeading(title),
                  ),
                  Center(
                    child: SizedBox(
                      width: 520,
                      height: height,
                      child: planning && images.isNotEmpty
                          ? Stack(
                              alignment: Alignment.center,
                              children: [
                                for (final (i, recipe) in images.indexed)
                                  Align(
                                    alignment: Alignment(
                                      images.length == 1
                                          ? 0
                                          : i == 0
                                          ? -0.75
                                          : 0.75,
                                      i == 0 ? 0.23 : -0.23,
                                    ),
                                    child: Transform.rotate(
                                      angle: i == 0 ? -0.12 : 0.12,
                                      child: FractionallySizedBox(
                                        widthFactor: .55,
                                        heightFactor: .68,
                                        child: Material(
                                          elevation: 6,
                                          shadowColor: Colors.black26,
                                          borderRadius: BorderRadius.circular(
                                            22,
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: InkWell(
                                            onTap: () => details(recipe),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Expanded(
                                                  child: IgnorePointer(
                                                    child: recipePhoto(
                                                      recipe,
                                                      height: height,
                                                    ),
                                                  ),
                                                ),
                                                Padding(
                                                  padding: const EdgeInsets.all(
                                                    10,
                                                  ),
                                                  child: Text(
                                                    recipe.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .titleSmall,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : Image.asset(
                              stock
                                  ? 'assets/images/zutio-pantry.png'
                                  : 'assets/images/zutio-shopping.png',
                              fit: BoxFit.contain,
                              excludeFromSemantics: true,
                            ),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(top: 20),
                    padding: EdgeInsets.fromLTRB(
                      22,
                      28,
                      22,
                      MediaQuery.paddingOf(context).bottom + 18,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              stock
                                  ? 'Was hast du zu Hause?'
                                  : planning
                                  ? 'Plane deine Woche'
                                  : 'Deine Einkaufsliste',
                              textAlign: TextAlign.center,
                              style: homeText(24, weight: FontWeight.w700),
                            ),
                            gap(10),
                            Text(
                              stock
                                  ? 'Melde dich an, um Kassenbons zu scannen und deinen Vorrat zu speichern.'
                                  : planning
                                  ? 'Melde dich an, um deinen Wochenplan zu erstellen und passende Rezepte für jeden Tag auszuwählen.'
                                  : 'Melde dich an, um Zutaten aus deinem Wochenplan zu übernehmen und Einkäufe abzuhaken.',
                              textAlign: TextAlign.center,
                              style: muted.copyWith(fontSize: 16),
                            ),
                            gap(22),
                            FilledButton.icon(
                              onPressed: signIn,
                              icon: Icon(
                                stock
                                    ? Icons.receipt_long_outlined
                                    : Icons.login,
                              ),
                              label: Text(
                                stock
                                    ? 'Kassenbon scannen'
                                    : 'Anmelden oder registrieren',
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (stock)
                              TextButton(
                                onPressed: signIn,
                                child: const Text('Artikel manuell hinzufügen'),
                              ),
                            if (!stock && !planning)
                              TextButton(
                                onPressed: () => homeShopping(offers: true),
                                child: const Text('Aktuelle Angebote ansehen'),
                              ),
                          ],
                        ),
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
}
