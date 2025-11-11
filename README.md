# Drought-Soil-Moisture-Deficit-Index

Agricultural drought protection tied to root-zone soil moisture anomalies.

## Overview

The Drought-Soil-Moisture-Deficit-Index is a comprehensive smart contract system designed to provide agricultural drought protection through advanced monitoring and automated payout mechanisms. This system leverages satellite data, in-situ sensor measurements, and standardized drought indices to protect farmers from crop losses due to soil moisture deficits during critical growth phases.

## System Architecture

This project consists of three interconnected smart contracts that work together to provide a complete drought protection solution:

### 1. SMC Oracle (`smc-oracle.clar`)

**Description:** Assimilates SMAP/SMOS + in-situ probes for volumetric water content

The SMC (Soil Moisture Content) Oracle serves as the data ingestion layer for the system. It processes and validates soil moisture readings from multiple sources:

- **SMAP (Soil Moisture Active Passive)** satellite data
- **SMOS (Soil Moisture and Ocean Salinity)** satellite data  
- **In-situ probe measurements** from ground-based sensors

The oracle aggregates these data sources to provide accurate volumetric water content measurements at various soil depths, with a focus on the root-zone where crops extract water.

**Key Functions:**
- Data validation and quality control
- Multi-source data fusion
- Temporal aggregation (dekadal/monthly)
- Spatial interpolation for coverage gaps
- Historical data storage and retrieval

### 2. Anomaly Engine (`anomaly-engine.clar`)

**Description:** Computes SPI/SSMI anomalies by dekad and crop calendar

The Anomaly Engine analyzes soil moisture data to identify drought conditions by calculating standardized indices:

- **SPI (Standardized Precipitation Index)** - measures precipitation deficits
- **SSMI (Standardized Soil Moisture Index)** - measures soil moisture anomalies

The engine computes anomalies relative to historical baselines, segmented by:
- **Dekad** (10-day periods) for fine temporal resolution
- **Crop calendar** phases (planting, vegetative, flowering, maturation)
- **Geographic regions** for localized monitoring

**Key Functions:**
- Historical baseline calculation
- Anomaly detection algorithms
- Severity classification (mild, moderate, severe, extreme)
- Trend analysis and forecasting
- Alert triggering for threshold breaches

### 3. Crop Payouts (`crop-payouts.clar`)

**Description:** Triggers indemnity when deficits persist through critical phenophases

The Crop Payouts contract manages the parametric insurance logic, automatically triggering indemnity payments when drought conditions meet predefined criteria:

**Trigger Conditions:**
- Soil moisture deficits below critical thresholds
- Persistence through sensitive crop growth stages (phenophases)
- Cumulative deficit exceeding coverage parameters

**Key Functions:**
- Policy registration and management
- Premium collection and pool management
- Automated payout calculation based on deficit severity
- Payout execution to policyholder addresses
- Claims history and audit trail
- Risk pooling and reserve management

## Use Cases

### Smallholder Farmers
Protects small-scale farmers from drought-induced crop failure by providing timely payments when soil moisture falls below critical levels during key growth stages.

### Agricultural Cooperatives
Enables cooperatives to offer affordable, transparent drought insurance to member farmers using blockchain-verified data and automated payouts.

### Crop Finance Institutions
Provides lenders with risk mitigation tools, allowing them to extend credit to farmers in drought-prone regions with greater confidence.

### Government Agricultural Programs
Supports public sector drought relief programs with transparent, data-driven mechanisms for distributing aid based on objective environmental measurements.

## Technical Approach

### Parametric Insurance Model
Unlike traditional insurance that requires loss assessments, this system uses objective environmental parameters (soil moisture) to trigger payouts automatically, reducing costs and delays.

### Multi-Source Data Validation
By combining satellite observations with ground sensors, the system achieves high accuracy while maintaining resilience against single-source failures or data gaps.

### Phenophase-Aware Protection
The system recognizes that drought impacts vary by crop growth stage, providing enhanced protection during critical phases like flowering and grain filling.

### Transparency and Auditability
All data inputs, anomaly calculations, and payout decisions are recorded on-chain, ensuring full transparency and enabling third-party verification.

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm (for testing)
- Basic understanding of Clarity smart contracts

### Installation

```bash
# Clone the repository
git clone https://github.com/ahmadzobolinks-sudo/Drought-Soil-Moisture-Deficit-Index.git

# Navigate to project directory
cd Drought-Soil-Moisture-Deficit-Index

# Install dependencies
npm install

# Check contract syntax
clarinet check
```

### Development

```bash
# Run tests
clarinet test

# Start local development environment
clarinet integrate

# Deploy to testnet
clarinet deploy --testnet
```

## Contract Deployment

The contracts should be deployed in the following order to establish proper dependencies:

1. `smc-oracle` - Data foundation layer
2. `anomaly-engine` - Processing and analysis layer  
3. `crop-payouts` - Application and payout layer

## Configuration

Contract parameters can be configured in `Clarinet.toml` for different deployment environments:

- **Devnet** - Local development with test data
- **Testnet** - Stacks testnet for integration testing
- **Mainnet** - Production deployment with live data

## Data Sources

### Satellite Data
- **SMAP:** NASA's L3 soil moisture product (36km resolution, 2-3 day revisit)
- **SMOS:** ESA's L3 soil moisture product (25km resolution, daily coverage)

### Ground Sensors
- Capacitance probes for volumetric water content
- Tensiometers for soil water potential
- Weather stations for precipitation and ET reference

## Security Considerations

- Oracle data is validated through multi-source consensus
- Payout calculations use deterministic algorithms verifiable on-chain
- Premium pools are segregated and protected from unauthorized access
- Emergency pause functionality for critical vulnerabilities
- Multi-signature requirements for administrative functions

## Roadmap

- **Phase 1:** Core contract development and testing ✓
- **Phase 2:** Oracle integration with satellite data providers
- **Phase 3:** Pilot program with smallholder cooperatives
- **Phase 4:** Regional expansion and multi-crop support
- **Phase 5:** Integration with agricultural lending platforms

## Contributing

Contributions are welcome! Please read our contributing guidelines and submit pull requests for review.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Contact

For questions, suggestions, or partnership inquiries, please open an issue or contact the development team.

## Acknowledgments

- NASA SMAP mission for soil moisture data
- ESA SMOS mission for complementary measurements
- FAO for crop calendar and phenophase guidance
- WMO for standardized drought index methodologies
