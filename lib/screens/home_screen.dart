import 'package:material_ui/material_ui.dart';

import '../services/event_service.dart';
import 'event_list_screen.dart';
import 'my_registrations_screen.dart';
import 'profile_screen.dart';

/// Main screen after login, with one tab for each part of the app.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.eventService});
  final EventService? eventService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // IndexedStack keeps each tab's state when the student switches tabs.
      body: IndexedStack(
        index: _tab,
        children: [
          EventListScreen(eventService: widget.eventService),
          const MyRegistrationsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.event), label: 'Events'),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            label: 'My Registrations',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
