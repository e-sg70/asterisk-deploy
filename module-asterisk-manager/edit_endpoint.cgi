#!/usr/local/bin/perl
# Copyright (c) 2026 Grigory Rusanovsky (e-sg70@mail.ru)
# Licensed under BSD 3-Clause. See project LICENSE for details.
# Create or edit an internal PJSIP endpoint

use strict;
use warnings;
no warnings 'redefine';
no warnings 'uninitialized';
require './asterisk_manager-lib.pl';
our (%in, %text, %config, $module_name);
&ReadParse();

&ui_print_header(undef, $text{'ep_title'}, "", undef, 1, 1);
&acl_can('endpoints') || &error($text{'eacl'});

my $id = $in{'id'};
my $d;
my $create = 1;
if ($id ne '') {
	$create = 0;
	$d = &get_endpoint($id);
	}
else {
	$d = { 'id' => '', 'context' => 'from-internal', 'callerid' => '',
	       'codecs' => 'ulaw alaw opus', 'transport' => '',
	       'dtmf' => 'rfc4733', 'username' => '', 'password' => '',
	       'max_contacts' => 1, 'qualify' => 60,
	       'rtp_symmetric' => 'yes', 'force_rport' => 'yes',
	       'rewrite_contact' => 'yes', 'direct_media' => 'no',
	       'media_encryption' => 'no' };
	}

print &ui_form_start("save_endpoint.cgi", "post");
print &ui_hidden("create", $create);
print &ui_hidden("oldid", $id);
print &ui_table_start($create ? $text{'ep_create_title'} :
			       $text{'ep_edit_title'});
if (!$create) {
	print &ui_table_row($text{'ep_id'}, "<b>".&html_escape($id)."</b>");
	print &ui_hidden("id", $id);
	}
else {
	print &ui_table_row($text{'ep_id'},
		&ui_textbox("id", $d->{'id'}, 20));
	}
print &ui_table_row($text{'ep_password'},
	&ui_password("password", $d->{'password'}, 30));
print &ui_table_row($text{'ep_callerid'},
	&ui_textbox("callerid", $d->{'callerid'}, 40));
print &ui_table_row($text{'ep_context'},
	&ui_textbox("context", $d->{'context'} ne '' ? $d->{'context'} :
		     'from-internal', 20));
print &ui_table_row($text{'ep_codecs'},
	&ui_textbox("codecs", $d->{'codecs'}, 40));
print &ui_table_hr();
print &ui_table_span("<b>".$text{'ep_advanced'}."</b>");

my @transports = map { [ $_, $_ ] } &list_transports();
print &ui_table_row($text{'ep_transport'},
	&ui_select("transport", $d->{'transport'},
		   [ [ '', '-' ], @transports ]));
print &ui_table_row($text{'ep_dtmf'},
	&ui_select("dtmf", $d->{'dtmf'},
		   [ [ 'rfc4733', 'rfc4733' ], [ 'inband', 'inband' ],
		     [ 'info', 'info' ], [ 'auto', 'auto' ],
		     [ 'none', 'none' ] ]));
print &ui_table_row($text{'ep_maxcontacts'},
	&ui_textbox("max_contacts", $d->{'max_contacts'}, 6));
print &ui_table_row($text{'ep_qualify'},
	&ui_textbox("qualify", $d->{'qualify'}, 6));
foreach my $b (['rtp_symmetric','ep_rtpsym'], ['force_rport','ep_forcerport'],
	       ['rewrite_contact','ep_rewrite'],
	       ['direct_media','ep_directmedia']) {
	my $v = $d->{$b->[0]};
	$v = 'yes' if ($v eq '' && $b->[0] =~ /^(rtp_symmetric|force_rport)$/);
	$v = 'no' if ($v eq '');
	# ui_yesno_radio ждёт 1/0; конфиг хранит yes/no — нормализуем,
	# иначе radio не выбирается и при сохранении значение теряется
	$v = ($v eq 'yes' || $v eq '1') ? 1 : 0;
	print &ui_table_row($text{$b->[1]},
		&ui_yesno_radio($b->[0], $v));
	}
print &ui_table_row($text{'ep_mediaenc'},
	&ui_select("media_encryption",
		   $d->{'media_encryption'} ne '' ? $d->{'media_encryption'} :
		   'no',
		   [ [ 'no', 'no' ], [ 'sdes', 'sdes' ],
		     [ 'dtls', 'dtls' ] ]));
print &ui_table_end();
print &ui_form_end([ [ undef, $text{'save'} ] ]);

if (!$create) {
	print &ui_form_start("delete_endpoint.cgi", "post");
	print &ui_hidden("id", $id);
	print &ui_form_end([ [ 'deleting', $text{'ep_delete'} ] ]);
	}

&ui_print_footer("list_endpoints.cgi", $text{'ep_return'});
