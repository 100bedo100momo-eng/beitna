import { StatusBar } from 'expo-status-bar';
import { I18nManager, StyleSheet, Text, View } from 'react-native';

I18nManager.allowRTL(true);

export default function App() {
  return (
    <View style={styles.container}>
      <Text style={styles.title}>بيتنا</Text>
      <Text style={styles.tagline}>فلوسنا في بيت واحد</Text>
      <Text style={styles.hint}>لسه مفيش عمليات الشهر ده</Text>
      <StatusBar style="dark" />
    </View>
  );
}

const styles = StyleSheet.create({
  container: {
    flex: 1,
    backgroundColor: '#F2E8D5',
    alignItems: 'center',
    justifyContent: 'center',
    padding: 24,
  },
  title: { fontSize: 40, color: '#C4572F', fontWeight: '700', writingDirection: 'rtl' },
  tagline: { fontSize: 18, color: '#2B2118', marginTop: 8, writingDirection: 'rtl' },
  hint: { fontSize: 16, color: '#7A6A58', marginTop: 32, writingDirection: 'rtl' },
});
