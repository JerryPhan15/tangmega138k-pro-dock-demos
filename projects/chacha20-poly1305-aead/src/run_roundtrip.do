# ============================================================
# Script ModelSim/QuestaSim: ChaCha20-Poly1305 AEAD full demo
# Run from ChaCha20_Poly1350/src:
#     do run_roundtrip.do
#
# Thesis-oriented waveform goals:
#   1. Show RFC 8439 input vector.
#   2. Show encryption steps: Poly1305 key, ChaCha20 keystream,
#      ciphertext generation, MAC generation.
#   3. Show decryption steps: recompute MAC, verify tag, recover
#      plaintext only when authentication succeeds.
#   4. Show negative authentication tests for modified tag and
#      modified ciphertext.
# ============================================================

onerror {quit -code 1}

# Clean work library for a deterministic simulation.
if {[file exists work]} {
    vdel -lib work -all
}
vlib work
vmap work work

# Compile in dependency order.
vlog -work work be_to_le_32.v
vlog -work work chacha20_qr.v
vlog -work work chacha20_core.v
vlog -work work poly1305_math.v
vlog -work work poly1305_core.v
vlog -work work aead_top.v
vlog -work work aead_decrypt_top.v
vlog -work work tb_aead_roundtrip.v

# +acc keeps internal nets/registers visible for waveform inspection.
vsim -voptargs=+acc work.tb_aead_roundtrip

catch {delete wave *}

# ============================================================
# 00 - Thesis verdict and phase markers
# ============================================================
add wave -divider "00 THESIS VERDICT / PHASE"
add wave -radix unsigned sim:/tb_aead_roundtrip/demo_phase
add wave -radix ascii    sim:/tb_aead_roundtrip/demo_phase_name
add wave -radix binary   sim:/tb_aead_roundtrip/encrypt_rfc_pass
add wave -radix binary   sim:/tb_aead_roundtrip/confidentiality_demo_pass
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_roundtrip_pass
add wave -radix binary   sim:/tb_aead_roundtrip/tag_tamper_pass
add wave -radix binary   sim:/tb_aead_roundtrip/ciphertext_tamper_pass
add wave -radix binary   sim:/tb_aead_roundtrip/overall_pass
add wave -radix unsigned sim:/tb_aead_roundtrip/ciphertext_mismatch_count
add wave -radix unsigned sim:/tb_aead_roundtrip/tag_mismatch_count
add wave -radix unsigned sim:/tb_aead_roundtrip/plaintext_mismatch_count
add wave -radix binary   sim:/tb_aead_roundtrip/sim_finished

# ============================================================
# 01 - Global control
# ============================================================
add wave -divider "01 GLOBAL CONTROL"
add wave -radix binary   sim:/tb_aead_roundtrip/clk
add wave -radix binary   sim:/tb_aead_roundtrip/rst_n
add wave -radix binary   sim:/tb_aead_roundtrip/start_encrypt
add wave -radix binary   sim:/tb_aead_roundtrip/start_decrypt

# ============================================================
# 02 - RFC 8439 inputs and expected outputs
# ============================================================
add wave -divider "02 RFC 8439 VECTOR"
add wave -radix hex      sim:/tb_aead_roundtrip/key
add wave -radix hex      sim:/tb_aead_roundtrip/nonce
add wave -radix hex      sim:/tb_aead_roundtrip/aad_bus
add wave -radix hex      sim:/tb_aead_roundtrip/plaintext_original_bus
add wave -radix hex      sim:/tb_aead_roundtrip/ciphertext_expected_bus
add wave -radix hex      sim:/tb_aead_roundtrip/tag_expected_bus

# ============================================================
# 03 - Encryption pipeline
# ============================================================
add wave -divider "03 ENCRYPT PIPELINE"
add wave -radix unsigned sim:/tb_aead_roundtrip/encrypt_state
add wave -radix binary   sim:/tb_aead_roundtrip/encrypt_done
add wave -radix binary   sim:/tb_aead_roundtrip/enc_cc_start
add wave -radix unsigned sim:/tb_aead_roundtrip/enc_cc_counter
add wave -radix binary   sim:/tb_aead_roundtrip/enc_cc_done
add wave -radix hex      sim:/tb_aead_roundtrip/enc_cc_keystream
add wave -radix hex      sim:/tb_aead_roundtrip/keystream_bus
add wave -radix binary   sim:/tb_aead_roundtrip/enc_poly_init
add wave -radix binary   sim:/tb_aead_roundtrip/enc_poly_ready
add wave -radix binary   sim:/tb_aead_roundtrip/enc_poly_valid
add wave -radix binary   sim:/tb_aead_roundtrip/enc_poly_last
add wave -radix binary   sim:/tb_aead_roundtrip/enc_poly_done
add wave -radix signed   sim:/tb_aead_roundtrip/enc_offset
add wave -radix hex      sim:/tb_aead_roundtrip/enc_poly_key
add wave -radix hex      sim:/tb_aead_roundtrip/enc_poly_data

# ============================================================
# 04 - Encryption output compared with RFC
# ============================================================
add wave -divider "04 ENCRYPT OUTPUT VS RFC"
add wave -radix hex      sim:/tb_aead_roundtrip/plaintext_original_bus
add wave -radix hex      sim:/tb_aead_roundtrip/ciphertext_bus
add wave -radix hex      sim:/tb_aead_roundtrip/ciphertext_expected_bus
add wave -radix hex      sim:/tb_aead_roundtrip/mac_tag
add wave -radix hex      sim:/tb_aead_roundtrip/tag_expected_bus

# ============================================================
# 05 - Valid decryption and round-trip comparison
# ============================================================
add wave -divider "05 DECRYPT VALID TAG / ROUND-TRIP"
add wave -radix unsigned sim:/tb_aead_roundtrip/decrypt_state
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_done
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_done_alias
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_auth_ok
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_tag_valid
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_plaintext_valid
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_auth_failed
add wave -radix unsigned sim:/tb_aead_roundtrip/decrypt_chacha_counter
add wave -radix hex      sim:/tb_aead_roundtrip/decrypt_received_tag
add wave -radix hex      sim:/tb_aead_roundtrip/decrypt_calc_tag
add wave -radix hex      sim:/tb_aead_roundtrip/plaintext_original_bus
add wave -radix hex      sim:/tb_aead_roundtrip/plaintext_recovered_bus

# ============================================================
# 06 - Decrypt internals: authentication before plaintext release
# ============================================================
add wave -divider "06 DECRYPT INTERNALS"
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/cc_start
add wave -radix unsigned sim:/tb_aead_roundtrip/u_decrypt/cc_counter
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/cc_done
add wave -radix hex      sim:/tb_aead_roundtrip/u_decrypt/cc_keystream
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/poly_init
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/poly_ready
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/poly_valid
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/poly_last
add wave -radix binary   sim:/tb_aead_roundtrip/u_decrypt/poly_done
add wave -radix signed   sim:/tb_aead_roundtrip/u_decrypt/offset
add wave -radix hex      sim:/tb_aead_roundtrip/u_decrypt/poly_key
add wave -radix hex      sim:/tb_aead_roundtrip/u_decrypt/poly_data

# ============================================================
# 07 - Security demonstrations
# ============================================================
add wave -divider "07 SECURITY DEMONSTRATIONS"
add wave -radix binary   sim:/tb_aead_roundtrip/confidentiality_demo_pass
add wave -radix binary   sim:/tb_aead_roundtrip/tag_tamper_pass
add wave -radix binary   sim:/tb_aead_roundtrip/ciphertext_tamper_pass
add wave -radix hex      sim:/tb_aead_roundtrip/decrypt_received_tag
add wave -radix hex      sim:/tb_aead_roundtrip/decrypt_calc_tag
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_tag_valid
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_auth_ok
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_auth_failed
add wave -radix binary   sim:/tb_aead_roundtrip/decrypt_plaintext_valid
add wave -radix hex      sim:/tb_aead_roundtrip/ciphertext_bus
add wave -radix hex      sim:/tb_aead_roundtrip/plaintext_recovered_bus

# Run until testbench $finish, then show the full timeline.
run -all
wave zoom full
