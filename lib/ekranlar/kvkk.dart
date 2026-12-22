import 'package:flutter/material.dart';

/// Metin değişirse sürümü artır: kullanıcılardan yeniden onay istenir.
const kvkkSurum = '2026-12-v2';

/// Veri sorumlusunun adı ve iletişim adresi. Yayınlamadan önce kendi bilgilerinle değiştir.
const veriSorumlusu = 'İnecekVar proje ekibi';
const iletisimEposta = 'iletisim@ornek.com';

class _Bolum {
  final String baslik;
  final String metin;
  const _Bolum(this.baslik, this.metin);
}

const _bolumler = <_Bolum>[
  _Bolum('1. Veri sorumlusu',
      '6698 sayılı Kişisel Verilerin Korunması Kanunu ("KVKK") kapsamında kişisel verileriniz veri sorumlusu sıfatıyla '
      '$veriSorumlusu tarafından aşağıda açıklanan şekilde işlenir. İletişim: $iletisimEposta'),
  _Bolum('2. Hangi verileri işliyoruz?',
      '• Hesap: e-posta adresiniz, şifrenizin geri döndürülemez özeti (şifrenin kendisi saklanmaz), adınız ve soyadınız. '
      'Paylaşımlarda yalnızca adınız ve soyadınızın baş harfi (ör. "Ayşe Y.") görünür; tam soyadınız kimseye gösterilmez.\n'
      '• Paylaşımlar: anlık durum, soru, cevap, hat puanı ve doluluk bildirimleriniz.\n'
      '• Konum — doluluk doğrulaması: "Otobüsteyim" dediğinizde o anki konumunuz yalnızca hattın güzergâhına yakın olup '
      'olmadığınızı kontrol etmek için sunucuya gönderilir. Konumunuz kaydedilmez; yalnızca "doğrulandı / doğrulanmadı" bilgisi saklanır.\n'
      '• Konum — canlı paylaşım: Yalnızca siz başlattığınızda, otobüsün yeri diğer yolculara gösterilir. '
      'Kim olduğunuz hiçbir zaman gösterilmez. Konum yaklaşık 11 metreye yuvarlanır, 2 dakikadan eski konum gösterilmez, '
      '5 dakikadan eski konum silinir. Paylaşım en fazla 2 saat sürer ve otobüsten indiğiniz anlaşılınca kendiliğinden durur.\n'
      '• Alarm ve bekleme: Durak alarmı ve "otobüs bekle" özelliklerinde konumunuz yalnızca telefonunuzda işlenir, sunucuya gönderilmez.\n'
      '• Teknik kayıtlar: hizmetin güvenliği için sunucu erişim kayıtları (IP adresi, zaman) hizmet sağlayıcılarımızca sınırlı süre tutulabilir.'),
  _Bolum('3. Neden işliyoruz? (amaç ve hukuki sebep)',
      '• Hesabınızı oluşturmak ve paylaşım yapabilmeniz: sözleşmenin kurulması ve ifası (KVKK md. 5/2-c).\n'
      '• Sahte hesap, spam, hakaret ve yanlış bilgiyi önlemek, topluluğun güvenliğini sağlamak: meşru menfaat (md. 5/2-f).\n'
      '• Canlı konum paylaşımı ve yurt dışına aktarım: açık rızanız (md. 5/1, md. 9).'),
  _Bolum('4. Kimlere aktarılıyor?',
      'Verileriniz satılmaz, reklam için kullanılmaz. Hizmetin çalışması için şu hizmet sağlayıcılar kullanılır:\n'
      '• Supabase: veritabanı ve hesap altyapısı. Sunucular Türkiye dışında olabilir.\n'
      '• Anthropic (Claude): paylaşımlarınızın ve adınızın uygunluğunu denetleyen yapay zekâ. Yalnızca denetlenecek metin '
      'gönderilir; e-posta, kimlik veya konum bilgisi gönderilmez. Sunucular ABD\'dedir.\n'
      '• OpenStreetMap: harita görüntüleri. Harita açıldığında cihazınızın IP adresi harita sunucusuna ulaşır.\n'
      '• Konya\'da ATUS, İzmir\'de İzmir Büyükşehir Belediyesi açık veri servisi: otobüs beklerken yalnızca durak numarası '
      'telefonunuzdan doğrudan bu servislere gönderilir.\n'
      'Bu nedenle verileriniz yurt dışına aktarılabilir; bunun için açık rızanız alınır (KVKK md. 9).'),
  _Bolum('5. Ne kadar süre saklanıyor?',
      '• Anlık durum ve doluluk bildirimleri: 20 dakika görünür, 7 gün sonra tamamen silinir.\n'
      '• Doluluk bildirimlerinden yalnızca anonim toplamlar kalıcı tutulur (il, hat, gün tipi, saat ve bildirim sayısı); kimin bildirdiği, konum ya da metin bu toplamlarda yoktur.\n'
      '• Soru, cevap ve puanlar: hesabınızı silene kadar (3 kişinin şikâyet ettiği paylaşım gizlenir).\n'
      '• Uygulama yöneticileri kurallara aykırı paylaşımları kaldırabilir; kaldırma işleminin tarihi ve hangi yöneticinin yaptığı kayda geçer, kaldırılan metin saklanmaz.\n'
      '• Haritadaki kişisel otobüsün adı, rengi ve modeli ile aradığın rotalar yalnızca telefonunda saklanır, sunucuya gönderilmez.\n'
      '• Canlı konum: en geç 5 dakika içinde silinir.\n'
      '• Yolculuk izi: yalnızca paylaşım sürerken tutulur, paylaşım bitince silinir. Silinmeden önce ilk ve son 300 metresi '
      'atılarak anonim güzergâh karelerine dönüştürülür; bir kare ancak 3 farklı yolculuktan sonra gösterilir.\n'
      '• "Otobüs geldi" bildirimleri: 7 gün sonra silinir; yalnızca anonim sefer saati toplamları (hat, durak, saat, sayı) kalır. '
      'Bildirim için konumunuz yalnızca durakta olduğunuzu kontrol etmekte kullanılır, kaydedilmez.\n'
      '• Yolcu durakları: eklediğiniz ya da onayladığınız durağın yeri ve adı herkese açıktır; kimin eklediği gösterilmez.\n'
      '• Hesap bilgileri: hesabınızı silene kadar. Hesabı sildiğinizde ona bağlı bütün kayıtlar kalıcı olarak silinir.'),
  _Bolum('6. Haklarınız (KVKK md. 11)',
      'Verilerinizin işlenip işlenmediğini öğrenme, bilgi isteme, amacını öğrenme, aktarıldığı kişileri bilme, eksik ya da yanlışsa '
      'düzeltilmesini, silinmesini isteme, itiraz etme ve zararın giderilmesini talep etme haklarına sahipsiniz. Hesabınızı ve '
      'verilerinizi uygulama içinden "Hesabım → Hesabımı sil" ile anında silebilirsiniz. Diğer talepler için: $iletisimEposta'),
  _Bolum('7. Güvenlik önlemleri',
      '• Bütün bağlantılar şifrelidir (HTTPS).\n'
      '• Oturum anahtarları telefonun güvenli kasasında (Keychain / şifreli depo) saklanır.\n'
      '• Veritabanında satır düzeyinde güvenlik kuralları vardır: kimse başkasının kaydını değiştiremez; kim olduğunuzu gösteren '
      'alanlar dışarıya kapalıdır.\n'
      '• Gizli anahtarlar uygulamanın içinde bulunmaz, yalnızca sunucuda tutulur.\n'
      '• Paylaşımlarda telefon, e-posta, kimlik numarası ve bağlantı engellenir.\n'
      '• Hesaplar e-posta doğrulaması ister; gönderi sayısı sınırlıdır.'),
];

/// Kayıt ve canlı paylaşımda istenen açık rıza metni.
const acikRizaMetni =
    'Kişisel verilerimin Aydınlatma Metni\'nde anlatılan şekilde işlenmesine ve hizmetin çalışması için yurt dışındaki hizmet '
    'sağlayıcılara (Supabase, Anthropic) aktarılmasına açık rıza veriyorum.';

const konumRizaMetni =
    'Konum paylaşımını başlattığımda, bindiğim otobüsün yerinin kimliğim gösterilmeden diğer yolculara gösterilmesine '
    've yolculuğumun, başı ve sonu çıkarılarak anonim güzergâh ve sefer saati istatistiklerinde kullanılmasına '
    'açık rıza veriyorum. Paylaşımı istediğim an durdurabilirim.';

class KvkkEkrani extends StatelessWidget {
  const KvkkEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Aydınlatma Metni')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Text('KVKK Aydınlatma Metni', style: t.headlineSmall),
        Text('Sürüm $kvkkSurum', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 12),
        for (final b in _bolumler) ...[
          Text(b.baslik, style: t.titleMedium),
          const SizedBox(height: 6),
          Text(b.metin, style: const TextStyle(height: 1.45)),
          const SizedBox(height: 18),
        ],
        Text('Açık rıza', style: t.titleMedium),
        const SizedBox(height: 6),
        const Text(acikRizaMetni, style: TextStyle(height: 1.45)),
        const SizedBox(height: 8),
        const Text(konumRizaMetni, style: TextStyle(height: 1.45)),
      ]),
    );
  }
}

void kvkkAc(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const KvkkEkrani()));
