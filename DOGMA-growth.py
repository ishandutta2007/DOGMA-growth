import matplotlib.pyplot as plt
import pandas as pd

# 1. Establish the historical headcount dataset
data = {
    "Company": ["DeepSeek", "OpenAI", "Grok", "Moonshot AI", "Anthropic", "Zhipu AI"],
    "2019": [10, 100, 2, 2, 5, 10],
    "2020": [20, 120, 5, 5, 10, 30],
    "2021": [50, 200, 10, 10, 30, 80],
    "2022": [100, 375, 20, 20, 80, 150],
    "2023": [200, 700, 50, 50, 150, 300],
    "2024": [300, 1200, 100, 100, 300, 500],
    "2025": [500, 2000, 200, 200, 500, 800],
}
engineer_pct = {
    "DeepSeek": 80,
    "OpenAI": 70,
    "Grok": 80,
    "Moonshot AI": 75,
    "Anthropic": 75,
    "Zhipu AI": 75,
}

df = pd.DataFrame(data)
years = ["2019", "2020", "2021", "2022", "2023", "2024", "2025"]

# Apply engineer percentage to the data
for company in df["Company"]:
    if company in engineer_pct:
        df.loc[df["Company"] == company, years] = df.loc[df["Company"] == company, years] * (engineer_pct[company] / 100.0)

# Convert back to integers
df[years] = df[years].astype(int)

# 2. Configure the plot canvas
plt.figure(figsize=(11, 6))
colors = {
    "DeepSeek": "#4D80E6",
    "OpenAI": "#10A37F",
    "Grok": "#000000",
    "Moonshot AI": "#FF4500",
    "Anthropic": "#D19C7C",
    "Zhipu AI": "#8A2BE2",
}

# 3. Plot a trendline for each company
n_years = len(years) - 1
for idx, row in df.iterrows():
    company = row["Company"]
    counts = [row[y] for y in years]
    
    # Calculate CAGR
    start_value = counts[0]
    end_value = counts[-1]
    
    # Avoid zero division if starting count is 0
    if start_value == 0:
        start_value = 1
        
    cagr = ((end_value / start_value) ** (1 / n_years)) - 1
    label_with_cagr = f"{company} (CAGR: {cagr*100:.1f}%)"
    
    plt.plot(
        years,
        counts,
        marker="o",
        linewidth=2.5,
        color=colors[company],
        label=label_with_cagr,
    )
    
    # Annotate each point for the company
    for i, count in enumerate(counts):
        plt.annotate(f"{count:,}", (years[i], count), textcoords="offset points", xytext=(0, 6), ha='center', fontsize=8, color=colors[company])

# Calculate and plot the total of all companies for each year
totals = df[years].sum()
plt.plot(
    years, 
    totals, 
    marker="D", 
    linewidth=3, 
    color="black", 
    linestyle="--",
    label="Total (All Companies)"
)
for i, total_val in enumerate(totals):
    plt.annotate(f"{total_val:,}", (years[i], total_val), textcoords="offset points", xytext=(0, 8), ha='center', fontsize=9, fontweight='bold')

# 4. Formatter enhancements for readability
plt.title("DOGMA Historical Engineer Headcount Trends (2019 - 2025)", fontsize=14, pad=15)
plt.xlabel("Fiscal Year", fontsize=11, labelpad=10)
plt.ylabel("Total Global Engineers", fontsize=11, labelpad=10)

# Formats large numbers on the Y-axis with commas (e.g., 1,500,000)
plt.gca().get_yaxis().set_major_formatter(
    plt.FuncFormatter(lambda x, p: format(int(x), ","))
)

# Optional: Uncomment the next line if you want to inspect growth curves clearly
plt.yscale('log')

plt.grid(True, linestyle="--", alpha=0.5)
plt.legend(title="Companies", frameon=True, facecolor="white")
plt.tight_layout()

# 5. Display the graph
plt.savefig("assets/DOGMA_growth.png")

# 6. Calculate and plot year-over-year growth
plt.figure(figsize=(11, 6))
df_growth = df.set_index('Company')[years].diff(axis=1).dropna(axis=1)

# Plotting using pandas wrapper around matplotlib
df_growth.T.plot(kind='bar', figsize=(11, 6), color=[colors[c] for c in df_growth.index], width=0.7, ax=plt.gca())

plt.title("DOGMA Year-over-Year Engineer Growth (2020 - 2025)", fontsize=14, pad=15)
plt.xlabel("Fiscal Year", fontsize=11, labelpad=10)
plt.ylabel("Net Engineer Change", fontsize=11, labelpad=10)
plt.xticks(rotation=0)

# Formats numbers with commas
plt.gca().get_yaxis().set_major_formatter(
    plt.FuncFormatter(lambda x, p: format(int(x), ","))
)

plt.grid(True, linestyle="--", alpha=0.5, axis='y')
plt.legend(title="Companies", frameon=True, facecolor="white")
plt.tight_layout()
plt.savefig("assets/DOGMA_yoy_growth.png")

plt.show()
