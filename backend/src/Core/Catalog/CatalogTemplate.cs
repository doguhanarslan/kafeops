namespace Core.Catalog;

/// <summary>The "standard coffee shop" catalog every new branch starts with. Branches edit their own copy.</summary>
public static class CatalogTemplate
{
    public static IEnumerable<Product> CreateProducts(Guid branchId) =>
        from line in Lines
        from name in line.Names
        select new Product { BranchId = branchId, Name = name, Category = line.Category, Unit = line.Unit };

    private static readonly (string Category, Unit Unit, string[] Names)[] Lines =
    [
        ("Ambalaj & Sarf", Unit.Pack,
        [
            "Pişirme Kağıdı", "Soğuk Bardak", "Balon Kapak Soğuk", "Düz Kapak Soğuk", "Küçük Boy Sıcak Bardak",
            "Orta Boy Sıcak Bardak", "Büyük Boy Sıcak Bardak", "Filtre Kahve Kağıdı", "Islak Mendil",
            "Plastik Çatal Kaşık", "Peçete", "POS Rulosu", "Flexy Rulosu", "Çöp Poşeti", "Siyah Eldiven",
        ]),
        ("Şurup & Aromalar", Unit.Piece,
        [
            "Blueberry Şurup", "Strawberry Şurup", "Mango Şurup", "Dragon Şurup", "Green Apple Şurup", "Banana Şurup",
            "Orange Mango Şurup", "Nane Şurup", "Şeftali Şurup", "Blue Hawaii Şurup", "Raspberry Şurup",
            "Cool Lime Şurup", "Nar Şurup", "Biscoff Şurup", "İtalyan Karamel Şurup", "Vanilya Şurup",
            "Caramel Şurup", "Coconut Şurup", "Maple Şurup", "Hazelnut Şurup",
        ]),
        ("Soslar & Kremalar", Unit.Piece,
        [
            "Strawberry Sos", "Çarkıfelek Sos", "Mango Sos", "Green Apple Sos", "Caramel Sos", "Çikolata Sos",
            "White Chocolate Sos", "Süt Reçeli", "KitKat Krema", "Antep Fıstığı Krema", "Fıstık Krema",
        ]),
        ("Toz & Tatlandırıcı", Unit.Pack,
        [
            "Tuz", "Salep Tozu", "Sıcak Çikolata Tozu", "Beyaz Çikolata Tozu", "Küp Şeker", "Base Tozu", "Matcha",
        ]),
        ("Toz & Tatlandırıcı", Unit.Kilogram, ["Bal", "Toz Şeker"]),
        ("Toz & Tatlandırıcı", Unit.Piece, ["Limonata Özü"]),
        ("Özel Bileşenler", Unit.Pack, ["Berry Hibiscus", "Bubble Yaban Mersini", "Bubble Lime"]),
        ("Çay & Kahve", Unit.Kilogram, ["Espresso", "Filtre Kahve"]),
        ("Çay & Kahve", Unit.Pack,
        [
            "Poşet Çay", "Türk Kahvesi", "Dibek Kahvesi", "Menengiç Kahvesi", "Damla Sakızlı Türk Kahvesi",
            "Papatya Çayı", "Nane Limon", "Ada Çayı", "Yasemin Çayı", "Kış Çayı", "Ihlamur",
        ]),
        ("Soğuk İçecekler", Unit.Liter, ["Süt", "Laktozsuz Süt", "Badem Sütü"]),
        ("Soğuk İçecekler", Unit.Piece,
        [
            "Su", "Soda", "Red Bull Zero", "Red Bull Yellow", "Red Bull Şekersiz", "Red Bull Lilac", "Red Bull Pink",
            "Red Bull Classic", "Pepsi", "Pepsi Zero", "Pepsi Vanilya", "Pepsi Çilek", "Lipton Şeftali",
            "Lipton Limon", "Lipton Spark", "Yedigün", "Smoothie",
        ]),
        ("Tatlı & Pasta", Unit.Piece,
        [
            "Marlenka", "Limonlu Cheesecake", "Oreo Cheesecake", "Lotus Cheesecake", "Orman Meyveli Cheesecake",
            "Caramel Cube", "Muz Rüyası", "San Sebastian", "Kruvasan", "Fıstıklı Lime Cube", "Snickers Pasta",
            "Tiramisu Cup", "Bal Badem Cup", "Vişneli Cup", "Latte Pasta", "Vişneli Brownie",
            "Beyaz Çikolatalı Brownie", "Pink Berry Mastic", "Passion Coco", "Cookie Pie", "Nutella Pasta",
        ]),
        ("Yiyecek (Tuzlu)", Unit.Piece,
        [
            "Karışık Pizza", "Margarita Pizza", "Tavuk Sandviç", "Dana Jambon Sandviç", "3 Peynir Haşhaş Sandviç",
        ]),
    ];
}
